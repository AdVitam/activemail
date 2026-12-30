# typed: strict
# frozen_string_literal: true

require_relative 'base'

module ActiveMail
  module Components
    # Bulletproof button: styles are inlined from the tokens (read at transform time)
    # so it survives clients that strip <style>.
    class Button < Base
      extend T::Sig

      LINE_HEIGHT = '1.25'

      # A `;` inside quotes or parentheses (data URI) does not end a declaration.
      DECLARATION = T.let(/(?:[^;"'(]|"[^"]*"|'[^']*'|\([^)]*\))+/, Regexp)
      PAINT = T.let(/\A(?:background|border|box-shadow)/i, Regexp)
      NO_BACKGROUND = T.let(/\Abackground\s*:\s*none\b/i, Regexp)
      PADDING = T.let(/\Apadding(?=\s*:)/i, Regexp)

      sig { override.params(node: Nokogiri::XML::Node, inner: String).returns(String) }
      def transform(node, inner)
        style = button_style(node)
        expand = class?(node, 'expand')
        paint, text = author_declarations(node)
        width = expand ? ' style="width:100%;"' : ''
        [
          %(<table#{class_attribute(node, root_classes(node))} #{TABLE_RESET}#{width}><tbody><tr><td>),
          %(<table #{TABLE_RESET}#{width}><tbody><tr><td#{css_attribute(cell_style(style, expand, paint))}>),
          control(node, inner, css_attribute(control_style(style, expand) + text)),
          '</td></tr></tbody></table></td></tr></tbody></table>'
        ].join
      end

      private

      sig { overridable.returns(String) }
      def root_class
        'button'
      end

      # One class for the dark rules of the secondary style: Outlook.com breaks `.button.secondary`.
      sig { params(node: Nokogiri::XML::Node).returns(String) }
      def root_classes(node)
        class?(node, 'secondary') ? "#{root_class} button-secondary" : root_class
      end

      sig { override.returns(T::Array[String]) }
      def consumed_attributes
        LINK_ATTRIBUTES
      end

      sig { params(node: Nokogiri::XML::Node).returns(ActiveMail::Tokens::ButtonStyle) }
      def button_style(node)
        core.config.tokens.button_style(class?(node, 'secondary') ? :secondary : :primary)
      end

      # Fill, corners and outline go to the cell, the rest to the text. A padding goes to both:
      # on the control it is clickable, and Outlook Word only reads the cell's `mso-padding-alt`.
      sig { params(node: Nokogiri::XML::Node).returns([T::Array[String], T::Array[String]]) }
      def author_declarations(node)
        declarations = node['style'].to_s.scan(DECLARATION).map(&:strip).reject(&:empty?)
        paint, text = declarations.partition { |declaration| declaration.match?(PAINT) }
        [paint + text.grep(PADDING).map { |declaration| declaration.sub(PADDING, 'mso-padding-alt') }, text]
      end

      sig { params(node: Nokogiri::XML::Node, inner: String, style: String).returns(String) }
      def control(node, inner, style)
        extra = passthrough_attributes(node)
        return %(<span#{extra}#{style}>#{inner}</span>) unless node.attr('href')

        anchor(node, inner, before: extra, after: style)
      end

      # Repeating the fill on the control would square off the rounded corners of the cell.
      sig { params(style: ActiveMail::Tokens::ButtonStyle, expand: T::Boolean, paint: T::Array[String]).returns(T::Array[String]) }
      def cell_style(style, expand, paint)
        [
          # Longhand: the inliner keeps a `background` next to an author's `background-color`,
          # but does not let `background:none` reset it.
          ("background-color:#{style.background}" if paint.grep(NO_BACKGROUND).empty?),
          "border-radius:#{style.radius}",
          ("border:1px solid #{style.border}" if style.border),
          "mso-padding-alt:#{style.padding}",
          ('text-align:center' if expand),
          *paint
        ].compact
      end

      sig { params(style: ActiveMail::Tokens::ButtonStyle, expand: T::Boolean).returns(T::Array[String]) }
      def control_style(style, expand)
        [
          "display:#{expand ? 'block' : 'inline-block'}",
          'text-decoration:none',
          "padding:#{style.padding}",
          "font-family:#{core.config.tokens.font!(:body)}",
          "line-height:#{LINE_HEIGHT}",
          "color:#{style.color}",
          'font-weight:bold'
        ]
      end

      sig { params(declarations: T::Array[String]).returns(String) }
      def css_attribute(declarations)
        %( style="#{escape_attr("#{declarations.join(';')};")}")
      end
    end
  end
end
