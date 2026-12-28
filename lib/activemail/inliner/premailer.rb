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
        # premailer is a hard runtime dependency (the default inliner), so require
        # can't fail — unlike the optional Roadie adapter, which guards LoadError.
        # Loaded on first use: premailer is slow to load and a :roadie or :null host never needs it.
        require_relative 'premailer/document'
        # warn_level NONE: premailer's un-inlinable-CSS warnings are noise at delivery
        # time; the quality layer is where coverage gaps should surface.
        inlined = Document.new(html, with_html_string: true, warn_level: ::Premailer::Warnings::NONE).to_inline_css
        ImportantStripper.call(inlined)
      end
    end
  end
end
