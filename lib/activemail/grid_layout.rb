# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

require_relative 'components/base'
require_relative 'grid_layout/column'
require_relative 'grid_layout/scope'

module ActiveMail
  # Sizes every <columns> in one pass, before any component is transformed: each one leaves with
  # its pixel `width`, a normalized `small` and `valign`, and the classes naming its gutters.
  class GridLayout
    extend T::Sig

    Node = T.type_alias { Nokogiri::XML::Node }
    ContentWidths = T.type_alias { T::Hash[Integer, Rational] }

    GHOST_CLOSE = '[if mso]></tr></table><![endif]'

    # nil when the host replaced <columns>: its own markup would not fit in our ghost tables.
    sig { params(core: ::ActiveMail::Core, components: T::Hash[String, Components::Base]).returns(T.nilable(GridLayout)) }
    def self.for(core, components)
      return unless components['columns'].is_a?(Components::Columns)

      new(core) { |tag| components[tag]&.horizontal_inset || Rational(0) }
    end

    # The block returns the horizontal padding a tag adds around the grid nested in it.
    sig { params(core: ::ActiveMail::Core, inset: T.proc.params(tag: String).returns(Rational)).void }
    def initialize(core, &inset)
      @core = core
      @inset = T.let(inset, T.proc.params(tag: String).returns(Rational))
    end

    sig { params(root: T.any(Nokogiri::XML::Document, Nokogiri::XML::DocumentFragment)).void }
    def call(root)
      content_widths = T.let({}, ContentWidths)
      # Document order: a column is always sized before the ones nested in it.
      root.css('columns').group_by { |node| node.parent.pointer_id }.each_value do |siblings|
        scope = scope_of(siblings.first, content_widths)
        runs(siblings).flat_map { |run| lines(run) }.each { |line| lay_out(line, scope, content_widths) }
      end
    end

    private

    sig { params(node: Node, content_widths: ContentWidths).returns(Scope) }
    def scope_of(node, content_widths)
      ancestors = node.ancestors.to_a
      parent = ancestors.index { |ancestor| ancestor.name == 'columns' }
      Scope.new(
        tokens: @core.config.tokens,
        column_count: @core.column_count,
        width: available_width(ancestors, parent, content_widths),
        nested: !parent.nil?,
        collapsed: ancestors.any? { |ancestor| collapsed_row?(ancestor) }
      )
    end

    sig { params(ancestors: T::Array[Node], parent: T.nilable(Integer), content_widths: ContentWidths).returns(Rational) }
    def available_width(ancestors, parent, content_widths)
      width = parent ? content_widths.fetch(ancestors.fetch(parent).pointer_id) : Rational(@core.container_width)
      width - ancestors.first(parent || ancestors.size).sum(Rational(0)) { |ancestor| @inset.call(ancestor.name) }
    end

    sig { params(node: Node).returns(T::Boolean) }
    def collapsed_row?(node)
      return false unless node.name == 'row'

      node.classes.include?('collapse')
    end

    sig { params(siblings: T::Array[Node]).returns(T::Array[T::Array[Node]]) }
    def runs(siblings)
      siblings.slice_when { |left, right| !adjacent?(left, right) }.to_a
    end

    # Blanks between two inline-block columns would render as a space and wrap the line.
    sig { params(left: Node, right: Node).returns(T::Boolean) }
    def adjacent?(left, right)
      between = T.let([], T::Array[Node])
      node = T.let(left.next, T.nilable(Node))
      until node.nil? || node == right
        between << node
        node = node.next
      end
      blanks, others = between.partition(&:blank?)
      return false unless others.all?(&:comment?)

      blanks.each(&:unlink)
      true
    end

    # Greedy, like the wrapping of inline-block columns: Outlook Word gets one ghost table per line.
    sig { params(run: T::Array[Node]).returns(T::Array[T::Array[[Node, Rational]]]) }
    def lines(run)
      filled = T.let(Rational(0), Rational)
      sized = run.zip(shares(run)).slice_before do |_node, size|
        share = T.let(size, Rational)
        overflow = filled + share > @core.column_count
        filled = overflow ? share : filled + share
        overflow
      end
      sized.to_a
    end

    # Unsized columns split what the sized ones leave on their line.
    sig { params(run: T::Array[Node]).returns(T::Array[Rational]) }
    def shares(run)
      sizes = run.map { |node| size(node, 'large') || size(node, 'small') }
      left_over = @core.column_count - (sizes.sum(&:to_i) % @core.column_count)
      sizes.map { |size| size ? Rational(size) : Rational(left_over, sizes.count(nil)) }
    end

    sig { params(node: Node, name: String).returns(T.nilable(Integer)) }
    def size(node, name)
      ActiveMail.parse_positive_integer(node[name])&.clamp(1, @core.column_count)
    end

    sig { params(line: T::Array[[Node, Rational]], scope: Scope, content_widths: ContentWidths).void }
    def lay_out(line, scope, content_widths)
      columns = line.each_with_index.map do |(node, share), index|
        column = Column.new(node, share, scope, first: index.zero?, last: index == line.size - 1)
        content_widths[node.pointer_id] = column.content_width
        column.tap(&:annotate)
      end
      wrap_in_ghost_table(line.map(&:first), columns.sum(&:width))
    end

    sig { params(nodes: T::Array[Node], width: Integer).void }
    def wrap_in_ghost_table(nodes, width)
      ghost_open = "[if mso]><table #{Components::Base::TABLE_RESET} width=\"#{width}\"><tr><![endif]"
      first = T.must(nodes.first)
      first.add_previous_sibling(Nokogiri::XML::Comment.new(first.document, ghost_open))
      T.must(nodes.last).add_next_sibling(Nokogiri::XML::Comment.new(first.document, GHOST_CLOSE))
    end
  end
end
