# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

require_relative '../components/base'
require_relative 'column'
require_relative 'scope'

module ActiveMail
  class GridLayout
    # The columns sharing one line: Outlook Word gets one ghost table per line.
    class Line
      extend T::Sig

      GHOST_CLOSE = '[if mso]></tr></table><![endif]'

      class << self
        extend T::Sig

        # Greedy, like the wrapping of inline-block columns.
        sig { params(run: T::Array[Node], column_count: Integer).returns(T::Array[Line]) }
        def split(run, column_count)
          filled = 0
          lines = run.slice_before do |node|
            share = size(node, column_count) || 1
            overflow = filled + share > column_count
            filled = overflow ? share : filled + share
            overflow
          end
          lines.map { |nodes| new(nodes, column_count) }
        end

        sig { params(node: Node, column_count: Integer).returns(T.nilable(Integer)) }
        def size(node, column_count)
          size = ActiveMail.parse_positive_integer(node['large']) || ActiveMail.parse_positive_integer(node['small'])
          size&.clamp(1, column_count)
        end
      end

      sig { params(nodes: T::Array[Node], column_count: Integer).void }
      def initialize(nodes, column_count)
        @nodes = nodes
        @column_count = column_count
      end

      sig { returns(Node) }
      def first = @nodes.fetch(0)

      sig { returns(Node) }
      def last = @nodes.fetch(-1)

      sig { params(scope: Scope).returns(T::Array[Column]) }
      def columns(scope)
        @nodes.zip(shares).map do |node, share|
          Column.new(node, T.must(share), scope, first: node == first, last: node == last)
        end
      end

      sig { params(from: Node, to: Node, width: Integer).void }
      def wrap_in_ghost_table(from, to, width)
        opening = "[if mso]><table #{Components::Base::TABLE_RESET} width=\"#{width}\"><tr><![endif]"
        from.add_previous_sibling(Nokogiri::XML::Comment.new(from.document, opening))
        to.add_next_sibling(Nokogiri::XML::Comment.new(to.document, GHOST_CLOSE))
      end

      private

      # Unsized columns split what the sized ones leave.
      sig { returns(T::Array[Rational]) }
      def shares
        sizes = @nodes.map { |node| Line.size(node, @column_count) }
        left_over = @column_count - sizes.sum(&:to_i)
        sizes.map { |size| size ? Rational(size) : Rational(left_over, sizes.count(nil)) }
      end
    end
  end
end
