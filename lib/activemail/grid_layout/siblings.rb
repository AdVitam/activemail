# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

module ActiveMail
  class GridLayout
    # Reads what stands around the columns of a row. Blanks, comments and <raw> blocks
    # (template conditions) do not interrupt a line of columns.
    class Siblings
      extend T::Sig

      TAG = T.let(%r{</?[a-z]}i, Regexp)
      COMMENT = T.let(/<!--.*?-->/m, Regexp)
      # Tags of a comment that Outlook reads, without those that enclose nothing.
      ENCLOSING_TAG = T.let(%r{<(/?)(?!(?:br|hr|img)\b)[a-z][^>]*(?<!/)>}i, Regexp)
      # Blanks a <raw> block would print: at its ends and between two template tags or comments.
      RAW_BLANKS = T.let(/\A\s+|\s+\z|(?<=[}>])\s+(?=\{%|\{\{~?(?:[#\/^!]|\s*else[\s~}])|<!--)/, Regexp)

      # `raws` maps the placeholder text of every <raw> block to its content.
      sig { params(raws: T::Hash[String, String]).void }
      def initialize(raws)
        @raws = raws
        @raw_blocks = T.let(Regexp.union(raws.keys), Regexp)
      end

      # Splits columns of one parent into runs that nothing else interrupts.
      sig { params(columns: T::Array[Node]).returns(T::Array[T::Array[Node]]) }
      def runs(columns)
        columns.slice_when { |left, right| (markers(left, :next).last || left).next != right }.to_a
               .each { |run| templated?(run) ? drop_blanks_around(run) : drop_blanks(run[0...-1].map { |column| markers(column, :next) }) }
      end

      # When the columns are all their parent holds, the ghost table also spans the markers around
      # them: a condition dropping the first or the last column must not take a table tag with it.
      sig { params(run: T::Array[Node]).returns([Node, Node]) }
      def bounds(run)
        first = run.fetch(0)
        last = run.fetch(-1)
        before = markers(first, :previous)
        after = markers(last, :next)
        return [first, last] if (before.last || first).previous || (after.last || last).next

        [outermost(before) || first, outermost(after) || last]
      end

      # Whether a template tag, a loop maybe, decides how many cells our ghost table gets.
      sig { params(run: T::Array[Node]).returns(T::Boolean) }
      def templated?(run)
        around(run).any? { |markers| within_markup(markers).any? { |marker| !source(marker).gsub(COMMENT, '').strip.empty? } }
      end

      private

      # Ours must stay within a ghost table of the author's, written in a comment or a <raw> block,
      # and out of what stands there by itself: content for Outlook would take the place of a cell.
      sig { params(markers: T::Array[Node]).returns(T.nilable(Node)) }
      def outermost(markers)
        within_markup(markers).reverse.find { |marker| wraps?(marker) }
      end

      sig { params(markers: T::Array[Node]).returns(T::Array[Node]) }
      def within_markup(markers)
        markers.take_while { |marker| !markup?(marker) }
      end

      sig { params(marker: Node).returns(T::Boolean) }
      def wraps?(marker)
        !source(marker).gsub(COMMENT) { |comment| half_condition?(comment) ? comment : '' }.strip.empty?
      end

      # `<!--[if !mso]><!-->` or `<!--<![endif]-->`
      sig { params(comment: String).returns(T::Boolean) }
      def half_condition?(comment)
        comment.include?('[if') != comment.include?('[endif]')
      end

      sig { params(marker: Node).returns(T::Boolean) }
      def markup?(marker)
        source(marker).gsub(COMMENT) { |comment| encloses?(comment) ? comment : '' }.match?(TAG)
      end

      sig { params(marker: Node).returns(String) }
      def source(marker)
        marker.to_html.gsub(@raw_blocks, @raws)
      end

      # Whether Outlook reads in this comment a tag that opens or closes around the columns.
      sig { params(comment: String).returns(T::Boolean) }
      def encloses?(comment)
        return false unless comment.start_with?('<!--[if')

        depth = 0
        comment.scan(ENCLOSING_TAG) do |(slash)|
          depth += slash == '/' ? -1 : 1
          return true if depth.negative?
        end
        depth.positive?
      end

      # The outermost blanks are not repeated by a loop, and may part two words: `Hello <raw>{{ name }}</raw>`.
      sig { params(run: T::Array[Node]).void }
      def drop_blanks_around(run)
        markers = around(run)
        first, last = markers.values_at(0, -1).map(&:last)
        leading = source(first)[/\A\s+/] if first
        trailing = source(last)[/\s+\z/] if last
        drop_blanks(markers)
        first.content = "#{leading}#{first.content}" if leading
        last.content = "#{last.content}#{trailing}" if trailing
      end

      # A blank between two inline-block columns would render as a space and wrap the line.
      sig { params(markers: T::Array[T::Array[Node]]).void }
      def drop_blanks(markers)
        markers.flatten.grep(Nokogiri::XML::Text) do |text|
          text.content = text.content.gsub(/\s+/, '')
          text.content.scan(@raw_blocks) { |placeholder| @raws[placeholder] = @raws.fetch(placeholder).gsub(RAW_BLANKS, '') }
        end
      end

      # The markers before the first column, then those after each one.
      sig { params(run: T::Array[Node]).returns(T::Array[T::Array[Node]]) }
      def around(run)
        [markers(run.fetch(0), :previous), *run.map { |column| markers(column, :next) }]
      end

      sig { params(node: Node, step: Symbol).returns(T::Array[Node]) }
      def markers(node, step)
        following = Enumerator.produce(node.public_send(step)) { |sibling| sibling.public_send(step) }
        following.take_while { |sibling| sibling && marker?(sibling) }
      end

      sig { params(node: Node).returns(T::Boolean) }
      def marker?(node)
        case node
        when Nokogiri::XML::Comment then true
        when Nokogiri::XML::Text then node.content.gsub(@raw_blocks, '').strip.empty?
        else false
        end
      end
    end
  end
end
