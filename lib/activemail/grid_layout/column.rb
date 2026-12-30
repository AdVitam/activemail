# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

require_relative 'scope'

module ActiveMail
  class GridLayout
    # One <columns> node, placed on its line.
    class Column
      extend T::Sig

      # `center` is not a valid value, but browsers read it as `middle`.
      VERTICAL_ALIGNMENTS = T.let({ 'middle' => 'middle', 'center' => 'middle', 'bottom' => 'bottom' }.freeze, T::Hash[String, String])

      sig { returns(Integer) }
      attr_reader :width

      sig { params(node: Nokogiri::XML::Node, share: Rational, scope: Scope, first: T::Boolean, last: T::Boolean).void }
      def initialize(node, share, scope, first:, last:)
        @node = node
        @scope = scope
        @left = T.let(first ? scope.outer_gutter : scope.inner_gutter, Symbol)
        @right = T.let(last ? scope.outer_gutter : scope.inner_gutter, Symbol)
        # Rounded down: one pixel too many would wrap the last column.
        @width = T.let((scope.width * share / scope.column_count).floor, Integer)
      end

      sig { returns(Integer) }
      def id = @node.pointer_id

      sig { returns(Rational) }
      def content_width
        Rational(width) - @scope.gutter_px(@left) - @scope.gutter_px(@right)
      end

      sig { void }
      def annotate
        @node['small'] = small.to_s
        @node['width'] = width.to_s
        @node['valign'] = valign
        gutter_classes(stacked: small == @scope.column_count).each { |name| @node.add_class(name) }
      end

      private

      sig { returns(Integer) }
      def small
        count = @scope.column_count
        (ActiveMail.parse_positive_integer(@node['small']) || count).clamp(1, count)
      end

      sig { returns(String) }
      def valign
        VERTICAL_ALIGNMENTS.fetch(@node['valign'].to_s.strip.downcase, 'top')
      end

      # A stacked column spans the screen: on mobile both its sides are outer ones.
      sig { params(stacked: T::Boolean).returns(T::Array[String]) }
      def gutter_classes(stacked:)
        outer = @scope.outer_gutter
        classes = { left: @left, right: @right }.filter_map { |side, gutter| "#{gutter}-#{side}" unless gutter == :gutter }
        classes << "stack-#{outer}" if stacked && [@left, @right].uniq != [outer]
        classes
      end
    end
  end
end
