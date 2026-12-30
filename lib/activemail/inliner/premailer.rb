# typed: strict
# frozen_string_literal: true

require_relative 'base'
require_relative 'important_stripper'

module ActiveMail
  module Inliner
    class Premailer < Base
      extend T::Sig

      sig { override.params(html: String).returns(String) }
      def inline(html)
        # Loaded on first use: premailer is slow to load and a host with another inliner never needs it.
        require_relative 'premailer/document'
        # warn_level NONE: premailer's un-inlinable-CSS warnings are noise at delivery
        # time; the quality layer is where coverage gaps should surface.
        # rgb_to_hex_attributes would turn a translucent background into an opaque one.
        inlined = Document.new(html, with_html_string: true, rgb_to_hex_attributes: false,
                                     warn_level: ::Premailer::Warnings::NONE).to_inline_css
        ImportantStripper.call(inlined)
      end
    end
  end
end
