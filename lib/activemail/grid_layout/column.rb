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

      # A column spans the whole line of a phone by default.
      sig { params(node: Nokogiri::XML::Node, column_count: Integer).returns(Integer) }
      def self.small(node, column_count)
        (ActiveMail.parse_positive_integer(node['small']) || column_count).clamp(1, column_count)
      end

      sig { returns(Integer) }
      attr_reader :width

      sig { params(node: Nokogiri::XML::Node, share: Rational, scope: Scope, gutters: Gutters, phone_gutters: Gutters).void }
      def initialize(node, share, scope, gutters:, phone_gutters:)
        @node = node
        @scope = scope
        @gutters = gutters
        @phone_gutters = phone_gutters
        # Rounded down: one pixel too many would wrap the last column.
        @width = T.let((scope.width * share / scope.column_count).floor, Integer)
      end

      sig { returns(Integer) }
      def id = @node.pointer_id

      sig { returns(Rational) }
      def content_width
        Rational(width) - @gutters.each_value.sum(Rational(0)) { |gutter| @scope.gutter_px(gutter) }
      end

      sig { void }
      def annotate
        @node['small'] = Column.small(@node, @scope.column_count).to_s
        @node['width'] = width.to_s
        @node['valign'] = valign
        gutter_classes.each { |name| @node.add_class(name) }
      end

      private

      sig { returns(String) }
      def valign
        VERTICAL_ALIGNMENTS.fetch(@node['valign'].to_s.strip.downcase, 'top')
      end

      # `.columns` carries :gutter. The phone classes are `!important`: set on one side alone, they
      # would leave a padding of the author on the other.
      sig { returns(T::Array[String]) }
      def gutter_classes
        desktop = @gutters.filter_map { |side, gutter| "#{gutter}-#{side}" unless gutter == :gutter }
        desktop + @phone_gutters.map { |side, gutter| "small-#{gutter}-#{side}" }
      end
    end
  end
end
