# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

require_relative 'components/base'
require_relative 'grid_layout/line'
require_relative 'grid_layout/scope'
require_relative 'grid_layout/siblings'

module ActiveMail
  # Sizes every <columns> in one pass, before any component is transformed: each one leaves with
  # its pixel `width`, a normalized `small` and `valign`, and the classes naming its gutters.
  class GridLayout
    extend T::Sig

    Node = T.type_alias { Nokogiri::XML::Node }
    ContentWidths = T.type_alias { T::Hash[Integer, Rational] }

    # nil when the host replaced <columns>: its own markup would not fit in our ghost tables.
    sig { params(core: ::ActiveMail::Core, components: T::Hash[String, Components::Base]).returns(T.nilable(GridLayout)) }
    def self.for(core, components)
      new(core, components) if components.each_value.any?(Components::Columns)
    end

    sig { params(core: ::ActiveMail::Core, components: T::Hash[String, Components::Base]).void }
    def initialize(core, components)
      @core = core
      @components = components
      @tags = T.let(tags_of(Components::Columns), T::Array[String])
      # <row> keeps its `collapse` class when the host replaces the component.
      @row_tags = T.let(['row', *tags_of(Components::Row)].uniq, T::Array[String])
      @container_tags = T.let(tags_of(Components::Container), T::Array[String])
    end

    # `raws` maps the placeholder text of every <raw> block to its content.
    sig { params(root: T.any(Nokogiri::XML::Document, Nokogiri::XML::DocumentFragment), raws: T::Hash[String, String]).void }
    def call(root, raws:)
      siblings = Siblings.new(raws)
      content_widths = T.let({}, ContentWidths)
      # Document order: a column is always sized before the ones nested in it.
      root.css(@tags.join(',')).group_by { |node| node.parent.pointer_id }.each_value do |columns|
        scope = scope_of(columns.first, content_widths)
        siblings.runs(columns).each { |run| lay_out(run, siblings, scope, content_widths) }
      end
    end

    private

    sig { params(type: T.class_of(Components::Base)).returns(T::Array[String]) }
    def tags_of(type)
      @components.select { |_tag, component| component.is_a?(type) }.keys
    end

    sig { params(node: Node, content_widths: ContentWidths).returns(Scope) }
    def scope_of(node, content_widths)
      ancestors = node.ancestors.to_a
      parent = ancestors.index { |ancestor| @tags.include?(ancestor.name) }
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
      [width - inset(ancestors.first(depth(ancestors, parent))), Rational(0)].max
    end

    # How many ancestors stand inside that width: a panel around the outermost <container> does not narrow it.
    sig { params(ancestors: T::Array[Node], parent: T.nilable(Integer)).returns(Integer) }
    def depth(ancestors, parent)
      outermost = parent || ancestors.rindex { |ancestor| @container_tags.include?(ancestor.name) }
      # It counts itself: a component derived from ours may pad its children.
      outermost ? outermost + 1 : ancestors.size
    end

    sig { params(nodes: T::Array[Node]).returns(Rational) }
    def inset(nodes)
      nodes.sum(Rational(0)) { |node| @components[node.name]&.horizontal_inset || Rational(0) }
    end

    sig { params(node: Node).returns(T::Boolean) }
    def collapsed_row?(node)
      @row_tags.include?(node.name) && node.classes.include?('collapse')
    end

    sig { params(run: T::Array[Node], siblings: Siblings, scope: Scope, content_widths: ContentWidths).void }
    def lay_out(run, siblings, scope, content_widths)
      first, last = siblings.bounds(run)
      templated = siblings.templated?(run)
      # Between two lines, one comment both closes and opens: a condition may drop it with its column.
      closing = ''
      Line.split(run, @core.column_count).each_with_index do |line, index|
        width = size(line, scope, content_widths)
        # Word would squeeze the cells a loop repeats into the width of those written.
        opening = "<table #{Components::Base::TABLE_RESET}#{" width=\"#{width}\"" unless templated}><tr>"
        (index.zero? ? first : line.first).add_previous_sibling(ghost(run, closing + opening))
        closing = '</tr></table>'
      end
      last.add_next_sibling(ghost(run, closing))
    end

    sig { params(run: T::Array[Node], markup: String).returns(Nokogiri::XML::Comment) }
    def ghost(run, markup)
      Nokogiri::XML::Comment.new(run.fetch(0).document, "[if mso]>#{markup}<![endif]")
    end

    sig { params(line: Line, scope: Scope, content_widths: ContentWidths).returns(Integer) }
    def size(line, scope, content_widths)
      line.columns(scope).sum do |column|
        column.annotate
        content_widths[column.id] = column.content_width
        column.width
      end
    end
  end
end
