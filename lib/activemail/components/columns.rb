# typed: strict
# frozen_string_literal: true

require_relative 'base'

module ActiveMail
  module Components
    # Fluid-hybrid column: inline-block + max-width stacks on small screens without a media query,
    # and the MSO ghost cell restores the grid in Outlook Word. GridLayout has already sized the node.
    class Columns < Base
      extend T::Sig

      # Moved from the cell, where they would leave the empty column box in the line. The box has its
      # own class for the first one, which would make it a block: Outlook.com breaks `.column.show-for-large`.
      BOX_CLASSES = T.let({ 'show-for-large' => 'column-for-large', 'hide-for-large' => 'hide-for-large' }.freeze, T::Hash[String, String])

      sig { override.params(node: Nokogiri::XML::Node, inner: String).returns(String) }
      def transform(node, inner)
        visibility = BOX_CLASSES.slice(*node.classes)
        visibility.each_key { |name| node.remove_class(name) }
        [
          %(<!--[if mso]><td width="#{node['width']}" valign="#{node['valign']}"><![endif]-->),
          %(<div class="#{['column', "small-#{node['small']}", *visibility.values].join(' ')}" style="#{box_style(node, visibility)}">),
          %(<table #{TABLE_RESET} width="100%"><tbody><tr>),
          %(<td valign="#{node['valign']}"#{root_attributes(node, classes: 'columns')}>#{inner}</td>),
          '</tr></tbody></table></div><!--[if mso]></td><![endif]-->'
        ].join
      end

      private

      # An inline display would beat the class that hides the box.
      sig { params(node: Nokogiri::XML::Node, visibility: T::Hash[String, String]).returns(String) }
      def box_style(node, visibility)
        display = 'display:inline-block;' unless visibility.key?('show-for-large')
        "#{display}width:100%;max-width:#{node['width']}px;vertical-align:#{node['valign']};"
      end

      sig { override.returns(T::Array[String]) }
      def consumed_attributes
        %w[small large width valign]
      end
    end
  end
end
