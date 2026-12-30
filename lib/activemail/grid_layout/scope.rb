# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

require_relative '../tokens'

module ActiveMail
  class GridLayout
    # By side, :left and :right.
    Gutters = T.type_alias { T::Hash[Symbol, Symbol] }

    # What the columns of one parent share. Gutters are named :edge (the container side),
    # :gutter (between two columns) or :flush (none).
    class Scope < T::Struct
      extend T::Sig

      const :tokens, ActiveMail::Tokens
      const :column_count, Integer
      const :width, Rational
      const :nested, T::Boolean
      const :collapsed, T::Boolean

      # The gutter on each side of a column, given the line it stands on.
      sig { params(node: Nokogiri::XML::Node, line: T::Array[Nokogiri::XML::Node]).returns(Gutters) }
      def gutters(node, line)
        { left: node == line.first ? outer_gutter : inner_gutter, right: node == line.last ? outer_gutter : inner_gutter }
      end

      sig { params(gutter: Symbol).returns(Rational) }
      def gutter_px(gutter)
        case gutter
        when :edge then tokens.spacing_px(:container_gutter)
        when :gutter then tokens.spacing_px(:sm)
        else Rational(0)
        end
      end

      private

      # A nested line already sits inside its parent column's gutters.
      sig { returns(Symbol) }
      def outer_gutter
        nested || collapsed ? :flush : :edge
      end

      sig { returns(Symbol) }
      def inner_gutter
        collapsed ? :flush : :gutter
      end
    end
  end
end
