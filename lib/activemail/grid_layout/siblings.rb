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
      # Blanks a <raw> block would print: at its ends and between two template tags or comments.
      RAW_BLANKS = T.let(/\A\s+|\s+\z|(?<=[}>])\s+(?=\{%|\{\{~?(?:[#\/^!]|\s*else[\s~}])|<)/, Regexp)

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
               .each { |run| run[0...-1].each { |column| drop_blanks_after(column) } }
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

        [outside_markup(before).last || first, outside_markup(after).last || last]
      end

      private

      # Ours must stay within a ghost table of the author's, written in a comment or a <raw> block.
      sig { params(markers: T::Array[Node]).returns(T::Array[Node]) }
      def outside_markup(markers)
        markers.take_while { |marker| !marker.content.gsub(@raw_blocks, @raws).match?(TAG) }
      end

      # A blank between two inline-block columns would render as a space and wrap the line.
      sig { params(column: Node).void }
      def drop_blanks_after(column)
        markers(column, :next).grep(Nokogiri::XML::Text) do |text|
          text.content = text.content.gsub(/\s+/, '')
          text.content.scan(@raw_blocks) { |placeholder| @raws[placeholder] = @raws.fetch(placeholder).gsub(RAW_BLANKS, '') }
        end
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
