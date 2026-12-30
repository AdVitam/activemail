# typed: strict
# frozen_string_literal: true

require_relative 'table_component'

module ActiveMail
  module Components
    class Row < TableComponent
      extend T::Sig

      sig { override.params(node: Nokogiri::XML::Node, inner: String).returns(String) }
      def transform(node, inner)
        # The author, or a component replacing <columns>, may bring its own cells.
        cells = node.elements.any? && node.elements.all? { |child| %w[td th].include?(child.name) }
        content = cells ? inner : "<td>#{inner}</td>"
        %(<table#{root_attributes(node, classes: 'row', layout_style: 'width:100%;')} #{TABLE_RESET}><tbody><tr>#{content}</tr></tbody></table>)
      end
    end
  end
end
