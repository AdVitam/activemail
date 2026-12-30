# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

module ActiveMail
  module Components
    # Fills the only line of a table: the author, or a component replacing <columns>, may bring
    # its own cells, and whatever stands beside them needs one.
    module LineCells
      Node = T.type_alias { Nokogiri::XML::Node }

      class << self
        extend T::Sig

        # Moves loose children into cells where they stand, then returns the content of the line.
        sig { params(node: Node, inner: String).returns(String) }
        def fill(node, inner)
          children = node.children.to_a
          return "<td>#{inner}</td>" unless children.any? { |child| cell?(child) } || raw_only?(children)

          children.chunk_while { |left, right| cell?(left) == cell?(right) }.each { |run| enclose(run) }
          inner
        end

        private

        sig { params(run: T::Array[Node]).void }
        def enclose(run)
          return if cell?(run.fetch(0)) || run.none? { |child| content?(child) }

          enclosed = trim(run)
          cell = Nokogiri::XML::Node.new('td', run.fetch(0).document)
          enclosed.fetch(0).add_previous_sibling(cell)
          enclosed.each { |child| cell.add_child(child) }
        end

        # A condition at either end may belong to the neighbouring cell, with the comments it holds.
        sig { params(run: T::Array[Node]).returns(T::Array[Node]) }
        def trim(run)
          2.times.reduce(run) do |nodes, _end|
            condition = nodes.take_while { |node| !content?(node) }.rindex { |node| raw?(node) }
            nodes.drop(condition ? condition + 1 : 0).drop_while { |node| filler?(node) }.reverse
          end
        end

        sig { params(node: Node).returns(T::Boolean) }
        def cell?(node)
          %w[td th].include?(node.name)
        end

        sig { params(node: Node).returns(T::Boolean) }
        def content?(node)
          !(node.comment? || filler?(node))
        end

        # A <raw> block alone may well print the cells.
        sig { params(nodes: T::Array[Node]).returns(T::Boolean) }
        def raw_only?(nodes)
          nodes.none? { |node| content?(node) } && nodes.any? { |node| raw?(node) }
        end

        sig { params(node: Node).returns(T::Boolean) }
        def raw?(node)
          node.is_a?(Nokogiri::XML::Text) && node.content.match?(Core::RAW_PLACEHOLDER)
        end

        # Blanks and <raw> blocks.
        sig { params(node: Node).returns(T::Boolean) }
        def filler?(node)
          return false unless node.text?

          node.content.gsub(Core::RAW_PLACEHOLDER, '').strip.empty?
        end
      end
    end
  end
end
