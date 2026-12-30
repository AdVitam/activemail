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

      # Clients drop or mangle these CSS color forms in a style attribute.
      UNSUPPORTED_COLOR = %r{\brgb\([^)]*[%/]|\brgba\(|\bhsla?\(|\bcolor-mix\(|\bvar\(}i

      sig { params(max_style_chars: Integer).void }
      def initialize(max_style_chars:)
        @max_style_chars = T.let(::ActiveMail.positive_integer!(:max_style_chars, max_style_chars), Integer)
      end

      sig { returns(T::Array[Rule]) }
      def rules
        [
          Rule.html(:head_style_size) { |doc, _html| head_style_size_message(doc) },
          Rule.html(:adjacent_braces) { |doc, html| adjacent_braces_message(doc, html) },
          Rule.html(:unsupported_color) { |doc, html| unsupported_color_message(doc, html) }
        ]
      end

      private

      sig { params(doc: Nokogiri::XML::Document).returns(T.nilable(String)) }
      def head_style_size_message(doc)
        size = doc.xpath('//style').sum { |style| style.text.length }
        "<style> blocks hold #{size} characters, exceeds #{@max_style_chars} (Gmail drops them)" if size > @max_style_chars
      end

      # The raw-string pre-checks keep the node scans off the common, clean path.
      sig { params(doc: Nokogiri::XML::Document, html: String).returns(T.nilable(String)) }
      def adjacent_braces_message(doc, html)
        return unless html.include?('}}')

        offenders = doc.xpath('//style').count { |style| style.text.include?('}}') }
        "#{offenders} <style> block(s) contain `}}`: Outlook.com drops everything after it, separate the braces" unless offenders.zero?
      end

      sig { params(doc: Nokogiri::XML::Document, html: String).returns(T.nilable(String)) }
      def unsupported_color_message(doc, html)
        return unless html.match?(UNSUPPORTED_COLOR)

        offenders = doc.xpath('//@style').filter_map { |style| style.value[UNSUPPORTED_COLOR] }
        return if offenders.empty?

        "#{offenders.size} inline style(s) use a color clients ignore (alpha, rgb(%), hsl, color-mix, var()), " \
          "write it in hexadecimal: #{offenders.uniq.first(3).join(', ')}"
      end
    end
  end
end
