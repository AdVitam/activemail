# typed: strict
# frozen_string_literal: true

require_relative 'button'

module ActiveMail
  module Components
    class Cta < Button
      extend T::Sig

      sig { override.params(node: Nokogiri::XML::Node, inner: String).returns(String) }
      def transform(node, inner)
        # A CTA without a link is an authoring bug — surface it at render time.
        raise ArgumentError, '<cta> requires an href attribute' if node.attr('href').to_s.strip.empty?

        super
      end

      private

      sig { override.returns(String) }
      def root_class
        'cta'
      end
    end
  end
end
