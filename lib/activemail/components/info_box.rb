# typed: strict
# frozen_string_literal: true

require_relative 'table_component'

module ActiveMail
  module Components
    class InfoBox < TableComponent
      extend T::Sig

      # Same width as the left border of `.info-box-inner`.
      BORDER_WIDTH = 5

      sig { override.overridable.params(node: Nokogiri::XML::Node, inner: String).returns(String) }
      def transform(node, inner)
        [
          %(<table class="info-box"#{passthrough_attributes(node)} style="width:100%;" #{TABLE_RESET}><tbody><tr>),
          %(<td#{class_attribute(node, 'info-box-inner')}#{style_attribute(node)}>#{inner}</td></tr></tbody></table>)
        ].join
      end

      sig { override.returns(Rational) }
      def horizontal_inset
        (2 * core.config.tokens.spacing_px(:md)) + BORDER_WIDTH
      end
    end
  end
end
