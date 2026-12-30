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
          lines = wrap(run, column_count) { |node| size(node, column_count) || 1 }
          shares = lines.map { |nodes| shares_of(nodes, column_count) }.reduce({}, :merge)
          desktop_lines = wrap(without(run, 'hide-for-large'), column_count) { |node| shares.fetch(node) }
          phone_lines = wrap(without(run, 'show-for-large'), column_count) { |node| Column.small(node, column_count) }
          lines.map { |nodes| new(nodes, shares, desktop_lines: desktop_lines, phone_lines: phone_lines) }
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

        # Unsized columns split what the sized ones leave.
        sig { params(nodes: T::Array[Node], column_count: Integer).returns(T::Hash[Node, Rational]) }
        def shares_of(nodes, column_count)
          sizes = nodes.to_h { |node| [node, size(node, column_count)] }
          left_over = column_count - sizes.each_value.sum(&:to_i)
          sizes.transform_values { |size| size ? Rational(size) : Rational(left_over, sizes.values.count(nil)) }
        end

        # Greedy, like the wrapping of inline-block columns.
        sig { params(run: T::Array[Node], column_count: Integer, share: T.proc.params(node: Node).returns(Numeric)).returns(T::Array[T::Array[Node]]) }
        def wrap(run, column_count, &share)
          filled = T.let(0, Numeric)
          run.slice_before do |node|
            overflow = filled + share.call(node) > column_count
            filled = overflow ? share.call(node) : filled + share.call(node)
            overflow
          end.to_a
        end
      end

      # `desktop_lines` and `phone_lines` hold only the columns shown there: a hidden one takes no gutter.
      sig do
        params(nodes: T::Array[Node], shares: T::Hash[Node, Rational], desktop_lines: T::Array[T::Array[Node]], phone_lines: T::Array[T::Array[Node]]).void
      end
      def initialize(nodes, shares, desktop_lines:, phone_lines:)
        @nodes = nodes
        @shares = shares
        @desktop_lines = desktop_lines
        @phone_lines = phone_lines
      end

      sig { returns(Node) }
      def first = @nodes.fetch(0)

      # A phone keeps the desktop gutters, unless one of them changes: the columns stay aligned.
      sig { params(scope: Scope).returns(T::Array[Column]) }
      def columns(scope)
        desktop = @nodes.to_h { |node| [node, scope.gutters(node, desktop_line(node))] }
        phone = @nodes.to_h { |node| [node, scope.gutters(node, line_of(node, @phone_lines) || desktop_line(node))] }
        phone.transform_values! { {} } if phone == desktop
        @nodes.map { |node| Column.new(node, @shares.fetch(node), scope, gutters: desktop.fetch(node), phone_gutters: phone.fetch(node)) }
      end

      private

      sig { params(node: Node).returns(T::Array[Node]) }
      def desktop_line(node)
        line_of(node, @desktop_lines) || @nodes
      end

      sig { params(node: Node, lines: T::Array[T::Array[Node]]).returns(T.nilable(T::Array[Node])) }
      def line_of(node, lines)
        lines.find { |line| line.include?(node) }
      end
    end
  end
end
