# typed: strict
# frozen_string_literal: true

require_relative 'table_component'

module ActiveMail
  module Components
    class Callout < TableComponent
      extend T::Sig

      sig { override.params(node: Nokogiri::XML::Node, inner: String).returns(String) }
      def transform(node, inner)
        [
          %(<table class="callout"#{passthrough_attributes(node)} style="width:100%;" #{TABLE_RESET}><tbody><tr>),
          %(<td#{class_attribute(node, 'callout-inner')}#{style_attribute(node)}>#{inner}</td></tr></tbody></table>)
        ].join
      end

      sig { override.returns(Rational) }
      def horizontal_inset
        2 * core.config.tokens.spacing_px(:md)
      end
    end
  end
end
