# typed: strict
# frozen_string_literal: true

require_relative 'table_component'

module ActiveMail
  module Components
    # The rule is a border of the cell: Outlook Word does not reliably draw one on a table.
    class HLine < TableComponent
      extend T::Sig

      sig { override.params(node: Nokogiri::XML::Node, _inner: String).returns(String) }
      def transform(node, _inner)
        [
          %(<table#{passthrough_attributes(node)} style="width:100%;" #{TABLE_RESET}><tbody><tr>),
          %(<td#{class_attribute(node, 'h-line')}#{style_attribute(node)}>&nbsp;</td></tr></tbody></table>)
        ].join
      end
    end
  end
end
