# typed: strict
# frozen_string_literal: true

require 'sorbet-runtime'

require_relative '../tokens'

module ActiveMail
  class GridLayout
    # What the columns of one parent share. Gutters are named :edge (the container side),
    # :gutter (between two columns) or :flush (none).
    class Scope < T::Struct
      extend T::Sig

      const :tokens, ActiveMail::Tokens
      const :column_count, Integer
      const :width, Rational
      const :nested, T::Boolean
      const :collapsed, T::Boolean

      # A nested line already sits inside its parent column's gutters.
      sig { returns(Symbol) }
      def outer_gutter
        nested || collapsed ? :flush : :edge
      end

      sig { returns(Symbol) }
      def inner_gutter
        collapsed ? :flush : :gutter
      end

      sig { params(gutter: Symbol).returns(Rational) }
      def gutter_px(gutter)
        case gutter
        when :edge then tokens.spacing_px(:container_gutter)
        when :gutter then tokens.spacing_px(:sm)
        else Rational(0)
        end
      end
    end
  end
end
