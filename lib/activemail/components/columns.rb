# typed: strict
# frozen_string_literal: true

require_relative 'base'

module ActiveMail
  module Components
    # Fluid-hybrid column: inline-block + max-width stacks on small screens without a media query,
    # and the MSO ghost cell restores the grid in Outlook Word. GridLayout has already sized the node.
    class Columns < Base
      extend T::Sig

      # On the cell they would leave the empty column box in the line.
      VISIBILITY_CLASSES = T.let(%w[show-for-large hide-for-large].freeze, T::Array[String])

      sig { override.params(node: Nokogiri::XML::Node, inner: String).returns(String) }
      def transform(node, inner)
        visibility = VISIBILITY_CLASSES.select { |name| node.classes.include?(name) }
        visibility.each { |name| node.remove_class(name) }
        [
          %(<!--[if mso]><td width="#{node['width']}" valign="#{node['valign']}"><![endif]-->),
          %(<div class="#{['column', "small-#{node['small']}", *visibility].join(' ')}" style="#{box_style(node, visibility)}">),
          %(<table #{TABLE_RESET} width="100%"><tbody><tr><td#{root_attributes(node, classes: 'columns')}>#{inner}</td></tr></tbody></table>),
          '</div><!--[if mso]></td><![endif]-->'
        ].join
      end

      private

      # An inline display would beat the class that hides the box.
      sig { params(node: Nokogiri::XML::Node, visibility: T::Array[String]).returns(String) }
      def box_style(node, visibility)
        display = 'display:inline-block;' unless visibility.include?('show-for-large')
        "#{display}width:100%;max-width:#{node['width']}px;vertical-align:#{node['valign']};"
      end

      sig { override.returns(T::Array[String]) }
      def consumed_attributes
        %w[small large width valign]
      end
    end
  end
end
