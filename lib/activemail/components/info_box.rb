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
          %(<table#{root_attributes(node, classes: 'info-box', layout_style: 'width:100%;')} #{TABLE_RESET}><tbody><tr>),
          %(<td class="info-box-inner">#{inner}</td></tr></tbody></table>)
        ].join
      end

      sig { override.returns(Rational) }
      def horizontal_inset
        (2 * core.config.tokens.spacing_px(:md)) + BORDER_WIDTH
      end
    end
  end
end
