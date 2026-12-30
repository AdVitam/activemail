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
          on_phone = run.reject { |node| node.classes.include?('show-for-large') }
          phone_lines = wrap(on_phone, column_count) { |node| Column.small(node, column_count) }
          wrap(run, column_count) { |node| size(node, column_count) || 1 }.map { |nodes| new(nodes, column_count, phone_lines) }
        end

        sig { params(node: Node, column_count: Integer).returns(T.nilable(Integer)) }
        def size(node, column_count)
          size = ActiveMail.parse_positive_integer(node['large']) || ActiveMail.parse_positive_integer(node['small'])
          size&.clamp(1, column_count)
        end

        private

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

      sig { params(nodes: T::Array[Node], column_count: Integer, phone_lines: T::Array[T::Array[Node]]).void }
      def initialize(nodes, column_count, phone_lines)
        @nodes = nodes
        @column_count = column_count
        @phone_lines = phone_lines
      end

      sig { returns(Node) }
      def first = @nodes.fetch(0)

      sig { params(scope: Scope).returns(T::Array[Column]) }
      def columns(scope)
        @nodes.zip(shares).map do |node, share|
          phone_line = @phone_lines.find { |line| line.include?(node) } || @nodes
          Column.new(node, T.must(share), scope, gutters: scope.gutters(node, @nodes), phone_gutters: scope.gutters(node, phone_line))
        end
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
