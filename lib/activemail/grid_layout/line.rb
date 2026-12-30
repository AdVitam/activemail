# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

require_relative 'column'
require_relative 'scope'

module ActiveMail
  class GridLayout
    # The columns sharing one line on desktop, and the lines they form on a phone.
    class Line
      extend T::Sig

      class << self
        extend T::Sig

        sig { params(run: T::Array[Node], column_count: Integer).returns(T::Array[Line]) }
        def split(run, column_count)
          desktop_lines = wrap_desktop(without(run, 'hide-for-large'), column_count)
          phone_lines = wrap(without(run, 'show-for-large'), column_count) { |node| Column.small(node, column_count) }
          wrap_desktop(run, column_count).map { |nodes| new(nodes, column_count, desktop_lines: desktop_lines, phone_lines: phone_lines) }
        end

        sig { params(node: Node, column_count: Integer).returns(T.nilable(Integer)) }
        def size(node, column_count)
          size = ActiveMail.parse_positive_integer(node['large']) || ActiveMail.parse_positive_integer(node['small'])
          size&.clamp(1, column_count)
        end

        private

        sig { params(run: T::Array[Node], hidden: String).returns(T::Array[Node]) }
        def without(run, hidden)
          run.reject { |node| node.classes.include?(hidden) }
        end

        sig { params(run: T::Array[Node], column_count: Integer).returns(T::Array[T::Array[Node]]) }
        def wrap_desktop(run, column_count)
          wrap(run, column_count) { |node| size(node, column_count) || 1 }
        end

        # Greedy, like the wrapping of inline-block columns.
        sig { params(run: T::Array[Node], column_count: Integer, share: T.proc.params(node: Node).returns(Integer)).returns(T::Array[T::Array[Node]]) }
        def wrap(run, column_count, &share)
          filled = 0
          run.slice_before do |node|
            overflow = filled + share.call(node) > column_count
            filled = overflow ? share.call(node) : filled + share.call(node)
            overflow
          end.to_a
        end
      end

      # `desktop_lines` and `phone_lines` hold only the columns shown there: a hidden one takes no gutter.
      sig do
        params(nodes: T::Array[Node], column_count: Integer, desktop_lines: T::Array[T::Array[Node]], phone_lines: T::Array[T::Array[Node]]).void
      end
      def initialize(nodes, column_count, desktop_lines:, phone_lines:)
        @nodes = nodes
        @column_count = column_count
        @desktop_lines = desktop_lines
        @phone_lines = phone_lines
      end

      sig { returns(Node) }
      def first = @nodes.fetch(0)

      sig { params(scope: Scope).returns(T::Array[Column]) }
      def columns(scope)
        @nodes.zip(shares).map do |node, share|
          desktop_line = line_of(node, @desktop_lines) || @nodes
          phone_line = line_of(node, @phone_lines) || desktop_line
          Column.new(node, T.must(share), scope, gutters: scope.gutters(node, desktop_line), phone_gutters: scope.gutters(node, phone_line))
        end
      end

      private

      sig { params(node: Node, lines: T::Array[T::Array[Node]]).returns(T.nilable(T::Array[Node])) }
      def line_of(node, lines)
        lines.find { |line| line.include?(node) }
      end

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
