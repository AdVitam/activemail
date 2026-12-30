# typed: strict
# frozen_string_literal: true

require 'sorbet-runtime'

module ActiveMail
  class Tokens
    # `border` nil means "no outline".
    class ButtonStyle < T::Struct
      extend T::Sig

      const :background, String
      const :color, String
      const :radius, String
      const :padding, String
      const :border, T.nilable(String)

      sig { params(tokens: ActiveMail::Tokens, variant: T.any(String, Symbol)).returns(ButtonStyle) }
      def self.from(tokens, variant)
        new(
          background: tokens.color!(variant),
          color: tokens.color!("#{variant}_text"),
          radius: tokens.radius!(:button),
          padding: "#{tokens.spacing!(:button_y)} #{tokens.spacing!(:button_x)}",
          border: tokens.color("#{variant}_border")
        )
      end
    end
  end
end
