# typed: strict
# frozen_string_literal: true

require 'sorbet-runtime'

module ActiveMail
  module Inliner
    # css_parser >= 3.8 writes `!important` into style attributes, where it beats the
    # responsive and dark `!important` rules and Outlook for Windows ignores the declaration.
    module ImportantStripper
      extend T::Sig

      # A <style> block is matched whole, so that its tags and rules are left alone.
      STYLE_BLOCK_OR_TAG = T.let(%r{<style\b.*?</style>|<[a-z](?:"[^"]*"|'[^']*'|[^'">])*+>}im, Regexp)
      # Every quoted value is consumed: a `style=` inside another attribute is never reached.
      ATTRIBUTE_VALUE = T.let(/(?<style>\sstyle\s*=\s*)?(?:"[^"]*"|'[^']*')/i, Regexp)
      IMPORTANT = T.let(/\s*!\s*important(?=\s*[;"'])/i, Regexp)

      sig { params(html: String).returns(String) }
      def self.call(html)
        html.gsub(STYLE_BLOCK_OR_TAG) do |match|
          next match if !match.include?('!') || match.match?(/\A<style\b/i)

          match.gsub(ATTRIBUTE_VALUE) { |value| Regexp.last_match(:style) ? value.gsub(IMPORTANT, '') : value }
        end
      end
    end
  end
end
