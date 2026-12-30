# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

require_relative 'rule'

module ActiveMail
  module Quality
    # The built-in rules that read the CSS: the <style> blocks and the style attributes.
    class BuiltinStyleRules
      extend T::Sig

      # Clients drop or mangle these CSS color forms in a style attribute: only names, #RRGGBB
      # and comma-separated rgb() are safe. For `cross-fade()`, Gmail drops the whole attribute.
      UNSUPPORTED_COLOR = %r{
        \brgb\((?!\s*[\d.]+\s*,\s*[\d.]+\s*,\s*[\d.]+\s*\))
        |\b(?:rgba|hsla?|hwb|lab|lch|oklab|oklch|color|color-mix|light-dark|var|cross-fade)\(
        |(?<![\w/&])\#(?:\h{8}|\h{4})\b
      }ix
      # Valid CSS that Gmail cannot parse: it then drops the whole <style> block.
      # https://developers.google.com/workspace/gmail/design/css
      # `!IMPORTANT`: https://github.com/hteumeuleu/email-bugs/issues/13
      # `unicode-range`: https://github.com/hteumeuleu/email-bugs/issues/167
      # The inliner splits `:not(.a, .b)` at the comma: the last alternative finds the orphan parenthesis.
      GMAIL_SYNTAX_ERROR = /
        (?<![\w-])(?:oklch|oklab|lch|lab|hwb|color|color-mix|cross-fade)\(
        |(?<![\w-])(?:rgb|hsl)a?\(\s*[^\s,()]+\s+[^\s,)]
        |:(?:is|where)\(
        |:not\([^)]*,
        |\[[^\]]*(?:["']\s*|\w\s+)[is]\s*\]
        |@media[^{;]*[<>=]
        |unicode-range\s*:[^;}]*(?-i:u\+(?:\h*\?|[a-fA-F])|U\+\?)
        |(?-i:!\s*(?!important\b)(?i:important\b))
        |(?<=\A|[{}])(?:[^(){}]|\([^()]*\))*\)
      /ix
      # Matched together: an apostrophe in a comment opens no string, and `/*` in a string no comment.
      CSS_COMMENT_OR_STRING = %r{/\*.*?\*/|(?<quote>["'])(?:\\.|(?!\k<quote>)[^\\\n])*\k<quote>}m

      sig { params(max_style_chars: Integer).void }
      def initialize(max_style_chars:)
        @max_style_chars = T.let(::ActiveMail.positive_integer!(:max_style_chars, max_style_chars), Integer)
      end

      sig { returns(T::Array[Rule]) }
      def rules
        [
          Rule.html(:head_style_size) { |doc, _html| head_style_size_message(doc) },
          Rule.html(:adjacent_braces) { |doc, html| adjacent_braces_message(doc, html) },
          Rule.html(:gmail_syntax) { |doc, _html| gmail_syntax_message(doc) },
          Rule.html(:unsupported_color) { |doc, html| unsupported_color_message(doc, html) }
        ]
      end

      private

      sig { params(doc: Nokogiri::XML::Document).returns(T.nilable(String)) }
      def head_style_size_message(doc)
        size = doc.xpath('//style').sum { |style| style.text.length }
        return if size <= @max_style_chars

        "<style> blocks hold #{size} characters, exceeds #{@max_style_chars} (Gmail drops the block that passes the limit and every one after it)"
      end

      # The raw-string pre-checks keep the node scans off the common, clean path.
      sig { params(doc: Nokogiri::XML::Document, html: String).returns(T.nilable(String)) }
      def adjacent_braces_message(doc, html)
        return unless html.include?('}}')

        offenders = doc.xpath('//style').count { |style| style.text.include?('}}') }
        "#{offenders} <style> block(s) contain `}}`: Outlook.com and the Outlook apps drop everything after it, separate the braces" unless offenders.zero?
      end

      sig { params(doc: Nokogiri::XML::Document).returns(T.nilable(String)) }
      def gmail_syntax_message(doc)
        offenders = doc.xpath('//style').filter_map { |style| gmail_syntax_error(style.text) }
        return if offenders.empty?

        "#{offenders.size} <style> block(s) use a syntax for which Gmail drops the whole block: #{offenders.uniq.first(3).join(', ')}"
      end

      sig { params(css: String).returns(T.nilable(String)) }
      def gmail_syntax_error(css)
        code = css.gsub(CSS_COMMENT_OR_STRING) { |token| token.start_with?('/*') ? '' : '""' }
        code[GMAIL_SYNTAX_ERROR] || ('unbalanced braces' unless code.count('{') == code.count('}'))
      end

      sig { params(doc: Nokogiri::XML::Document, html: String).returns(T.nilable(String)) }
      def unsupported_color_message(doc, html)
        return unless html.match?(UNSUPPORTED_COLOR)

        offenders = doc.xpath('//@style').filter_map { |style| style.value[UNSUPPORTED_COLOR] }
        return if offenders.empty?

        "#{offenders.size} style(s) use a color or image function clients drop (alpha, spaces or % in rgb(), hsl(), oklch(), var(), " \
          "cross-fade()…), write colors as #RRGGBB: #{offenders.uniq.first(3).join(', ')}"
      end
    end
  end
end
