# frozen_string_literal: true

require 'test_helper'
require 'support/scss_compiler'

class ScssFrameworkTest < ActiveMailTest
  SCSS_DIR = File.expand_path('../app/assets/stylesheets/activemail', __dir__)

  def read(partial)
    File.read(File.join(SCSS_DIR, partial))
  end

  def host(config = '')
    ScssCompiler.compile(%(@use "activemail/activemail" with (#{config});))
  end

  EVERY_COMPONENT = <<~INKY.freeze
    <!DOCTYPE html><html><body class="body"><wrapper><container><row><columns>
      <p>p</p><ul><li>li</li></ul><table><tr><th scope="col">th</th></tr></table>#{(1..6).map { |n| "<h#{n}>h</h#{n}>" }.join}
      #{%w[button cta].product(['', 'secondary']).map { |tag, name| %(<#{tag} href="#" class="#{name}"><span>go</span></#{tag}>) }.join}
      <callout>panel</callout><info-box>panel</info-box>
    </columns></row></container></wrapper></body></html>
  INKY

  def block(selector, css)
    css[/^#{Regexp.escape(selector)}\s*\{[^}]*\}/m].to_s
  end

  def width_queries(css)
    css.scan(/@media only screen and (\([^)]+\))/).flatten.uniq.sort
  end

  def selectors(css)
    css.scan(/^\s*([^@{}]+?)\s*\{/).flatten.flat_map { |list| list.split(/,\s*/) }
  end

  def test_no_partial_uses_the_legacy_import
    Dir.glob(File.join(SCSS_DIR, '*')).each do |file|
      refute_match(/@import/, File.read(file), "#{File.basename(file)} still uses @import")
    end
  end

  def test_compiles_without_any_deprecation
    refute_empty ScssCompiler.compile
  end

  def test_dark_rules_are_the_same_for_both_mechanisms
    css = ScssCompiler.compile
    apple = selectors(css[/@media \(prefers-color-scheme: dark\) \{.*?\n\}/m])
    outlook = selectors(css[/@media screen and \(max-width: 9999px\) \{.*?\n\}/m])

    refute_empty apple
    assert_equal(apple.map { |selector| "[data-ogsc] #{selector}" }, outlook)
    assert_match(/body\[data-ogsc\] \{\s*background-color: #[0-9a-f]{6} !important/, css)
  end

  # Outlook.com only renames the first class of a chain. The other rules are inlined before delivery.
  def test_no_rule_left_to_the_client_chains_classes
    queries = ScssCompiler.compile.scan(/^@media.*?\n\}/m)

    assert_operator queries.size, :>=, 4
    assert_empty selectors(queries.join("\n")).grep(/\.[\w-]+\./)
  end

  def test_every_dark_rule_reaches_the_markup_of_a_component
    doc = Nokogiri::HTML(render(EVERY_COMPONENT))
    dark = selectors(ScssCompiler.compile[/@media \(prefers-color-scheme: dark\) \{.*?\n\}/m])

    assert_empty(dark.reject { |selector| doc.at_css(selector) })
  end

  # The text color is inlined on it: text outside of a cell would stay dark on dark.
  def test_dark_mode_recolors_the_element_that_carries_the_text_color
    css = ScssCompiler.compile('@use "activemail/activemail" with ($am-text: #010203, $am-dark-text: #040506);')

    assert_match(/^\.body \{\s*color: #010203/, css)
    assert_match(/^  \.body,[^{}]*\{\s*color: #040506 !important/, css)
    assert_match(/^  \[data-ogsc\] \.body,[^{}]*\{\s*color: #040506 !important/, css)
  end

  def test_host_adds_dark_rules_through_the_public_mixin
    css = ScssCompiler.compile(<<~SCSS)
      @use "activemail/activemail" as am with ($am-dark-panel: #010203);
      @include am.am-dark { .quote { color: am.$am-dark-panel !important; } }
    SCSS

    assert_match(/@media \(prefers-color-scheme: dark\) \{\s*\.quote \{\s*color: #010203/, css)
    assert_match(/\[data-ogsc\] \.quote \{\s*color: #010203/, css)
  end

  def test_the_public_mixin_works_inside_a_rule
    css = ScssCompiler.compile(<<~SCSS)
      @use "activemail/activemail" as am;
      .quote, .panel { @include am.am-dark { color: #010203 !important; a { color: #040506 !important; } } }
    SCSS

    assert_match(/@media \(prefers-color-scheme: dark\) \{\s*\.quote, \.panel \{\s*color: #010203/, css)
    assert_match(/\[data-ogsc\] \.quote, \[data-ogsc\] \.panel \{\s*color: #010203/, css)
    assert_match(/\[data-ogsc\] \.quote a, \[data-ogsc\] \.panel a \{\s*color: #040506/, css)
    refute_match(/(?:quote|panel) \[data-ogsc\]/, css)
  end

  def test_disabling_dark_mode_also_silences_the_host_rules
    css = ScssCompiler.compile(<<~SCSS)
      @use "activemail/activemail" as am with ($am-dark-enabled: false);
      @include am.am-dark { .quote { color: red; } }
    SCSS

    refute_match(/prefers-color-scheme|data-ogsc|quote/, css)
  end

  def test_default_colors_compile_to_hexadecimal
    refute_match(/rgb|hsl/, ScssCompiler.compile)
  end

  def test_dark_mode_goes_through_the_button_layer
    dark = read('_dark.scss')

    assert_includes dark, '$am-button-primary-bg'
    assert_includes dark, '$am-button-secondary-color'
    refute_match(/\$am-color-(primary|secondary|button-text)\b/, dark)
  end

  def test_dark_mode_uses_secondary_button_tokens
    ActiveMail.tokens.color(:secondary_text, '#123456')
    css = ScssCompiler.compile

    assert_match(/\.button-secondary a[^{]*\{[^}]*color: #123456 !important/m, css)
  end

  def test_host_overrides_tokens_through_use_with
    css = host('$am-color-primary: #ff0000, $am-container-width: 480px')

    assert_match(/max-width: 480px/, block('.container', css))
    assert_match(/background: #ff0000 !important/, css)
  end

  def test_host_overrides_the_dark_palette
    css = host('$am-dark-bg: #010101, $am-dark-link: #020202')

    assert_match(/body \{\s*background-color: #010101 !important/, css)
    assert_match(/\ba \{\s*color: #020202 !important/, css)
  end

  def test_only_settings_declares_configurable_variables
    Dir.glob(File.join(SCSS_DIR, '*.scss')).each do |file|
      next if File.basename(file) == '_settings.scss'

      refute_match(/!default/, File.read(file), "#{File.basename(file)} declares a variable a host cannot configure")
    end
  end

  def test_host_overrides_the_button_layer
    css = host('$am-button-secondary-color: #010203')

    assert_match(/color: #010203 !important/, css)
  end

  def test_secondary_button_color_follows_secondary_text_then_button_text
    assert_includes ScssCompiler.compile, 'color: #ffffff !important'

    ActiveMail.tokens.color(:button_text, '#111111')

    assert_includes ScssCompiler.compile, 'color: #111111 !important'

    ActiveMail.tokens.color(:secondary_text, '#222222')

    assert_includes ScssCompiler.compile, 'color: #222222 !important'
  end

  def test_info_box_follows_its_tokens
    ActiveMail.tokens.color(:info_box_border, '#abcdef')
    ActiveMail.tokens.color(:info_box_background, '#fedcba')
    ActiveMail.tokens.color(:info_box_text, '#012345')
    css = ScssCompiler.compile

    assert_match(/border-left: 5px solid #abcdef/, css)
    assert_match(/background-color: #fedcba/, block('.info-box-inner', css))
    assert_match(/(?<!-)color: #012345/, block('.info-box-inner', css))
  end

  def test_the_page_and_the_callout_follow_the_background_token
    ActiveMail.tokens.color(:background, '#fedcba')
    css = ScssCompiler.compile

    ['body', '.callout-inner'].each { |selector| assert_match(/background-color: #fedcba/, block(selector, css), selector) }
  end

  def test_the_callout_carries_the_text_color
    ActiveMail.tokens.color(:text, '#012345')

    assert_match(/(?<!-)color: #012345/, block('.callout-inner', ScssCompiler.compile))
  end

  # The transpiler sizes the columns nested in a panel from this token.
  def test_the_padding_of_the_panels_follows_the_spacing_token
    ActiveMail.tokens.spacing :md, '24px'
    css = ScssCompiler.compile

    %w[.callout-inner .info-box-inner].each { |panel| assert_match(/padding: 24px;/, block(panel, css), panel) }
  end

  def test_callout_inner_has_no_border_color
    refute_match(/border-left-color/, block('.callout-inner', ScssCompiler.compile))
  end

  def test_breakpoint_follows_the_container_width
    assert_equal ['(max-width: 599px)', '(min-width: 600px)'], width_queries(ScssCompiler.compile)

    ActiveMail.configuration.container_width = 480

    assert_equal ['(max-width: 479px)', '(min-width: 480px)'], width_queries(ScssCompiler.compile)
    assert_equal ['(max-width: 639px)', '(min-width: 640px)'], width_queries(host('$am-breakpoint: 640px'))
  end

  def test_h_line_rules
    css = ScssCompiler.compile

    assert_match(/border-top: 1px solid #e5e7eb/, block('.h-line', css))
    assert_match(/font-size: 1px;\s*line-height: 1px/, css)
  end

  def test_mobile_rules_widen_the_columns
    query = ScssCompiler.compile[/@media only screen and \(max-width: 599px\)\s*\{.*?\n\}/m].to_s

    assert_match(/\.column\s*\{\s*max-width: 100% !important;/, query)
    assert_match(/\.small-4\s*\{\s*width: 33\.33\d+% !important;/, query)
    refute_includes query, '.small-12'
    { 'edge-left' => 16, 'gutter-right' => 8, 'flush-right' => 0 }.each do |name, pixels|
      assert_match(/\.small-#{name} \{\s*padding-#{name.split('-').last}: #{pixels}(px)? !important;/, query)
    end
  end

  def test_column_gutters_follow_the_spacing_tokens
    ActiveMail.tokens.spacing :container_gutter, '30px'
    ActiveMail.tokens.spacing :sm, '10px'
    css = ScssCompiler.compile

    assert_match(/padding-left: 10px;\s*padding-right: 10px;/, block('.columns', css))
    %w[left right].each do |side|
      assert_match(/padding-#{side}: 30px;/, block(".edge-#{side}", css))
      assert_match(/\.small-edge-#{side} \{\s*padding-#{side}: 30px !important;/, css)
      assert_match(/\.small-gutter-#{side} \{\s*padding-#{side}: 10px !important;/, css)
    end
  end

  def test_block_grid_up_n_rules_follow_the_column_count
    css = ScssCompiler.compile

    assert_match(/\.block-grid\.up-3 > tbody > tr > th[^{]*\{\s*width: 33\.33/, css)
    assert_includes css, '.block-grid.up-12'
    refute_includes host('$am-column-count: 4'), '.block-grid.up-5'

    ActiveMail.configuration.column_count = 4

    assert_match(/\.small-1 \{\s*width: 25% !important;/, ScssCompiler.compile)
    refute_includes ScssCompiler.compile, '.block-grid.up-5'
  end

  def test_menu_item_padding_follows_the_spacing_tokens
    assert_match(/padding: 8px 16px/, block('.menu-item', ScssCompiler.compile))
  end

  def test_dark_mode_targets_links_and_spans_of_both_buttons
    css = ScssCompiler.compile

    %w[.button .cta .button-secondary].each do |root|
      assert_match(/#{Regexp.escape(root)} a,\s*#{Regexp.escape(root)} span/, css)
    end
  end

  def test_buttons_are_painted_inline_only
    assert_empty selectors(ScssCompiler.compile.gsub(/^@media.*?\n\}/m, '')).grep(/\.(?:button|cta)\b/)
  end

  def test_dark_colors_that_win_on_each_component
    ActiveMail.tokens.load(color: { primary: '#010101', button_text: '#020202', secondary: '#030303', secondary_text: '#040404' })
    css = host('$am-dark-panel: #050505, $am-dark-text: #060606')

    %w[button cta].each do |tag|
      { '' => %w[#010101 #020202], 'secondary' => %w[#030303 #040404] }.each do |name, (fill, text)|
        doc = Nokogiri::HTML.fragment(render(%(<#{tag} class="#{name}" href="#"><span>go</span></#{tag}>)))

        assert_equal [fill, text, text], [dark(doc, 'table table td', 'background', css), dark(doc, 'a', 'color', css), dark(doc, 'span', 'color', css)]
      end
    end
    %w[callout info-box].each do |tag|
      doc = Nokogiri::HTML.fragment(render("<#{tag}>x</#{tag}>"))

      assert_equal(%w[#050505 #060606], %w[background color].map { |property| dark(doc, "td.#{tag}-inner", property, css) })
    end
  end

  def test_the_documented_rule_restores_the_dark_fill_of_a_button
    recipe = File.read(File.expand_path('../UPGRADING.md', __dir__))[/^@include am\.am-dark \{\n  \.danger.*?^\}/m]
    css = ScssCompiler.compile(%(@use "activemail/activemail" as am;\n#{recipe}))

    %w[button cta].each do |tag|
      doc = Nokogiri::HTML.fragment(render(%(<#{tag} class="danger" href="#">go</#{tag}>)))

      assert_equal '#cc0000', dark(doc, 'table table td', 'background', css), tag
    end
  end

  def test_dark_colors_reach_every_element_that_holds_text
    css = host('$am-dark-text: #060606, $am-dark-bg: #090909')
    doc = Nokogiri::HTML('<body><div class="body"></div></body>')

    %w[body .body].each { |root| assert_equal(%w[#060606 #090909], %w[color background].map { |property| dark(doc, root, property, css) }) }
    %w[p li td th h1 h2 h3 h4 h5 h6].each do |tag|
      assert_equal '#060606', dark(Nokogiri::HTML("<body>#{Nokogiri::XML::Node.new(tag, doc).to_html}</body>"), tag, 'color', css), tag
    end
  end

  # https://www.w3.org/TR/WCAG22/#contrast-minimum
  def test_the_default_dark_text_is_legible_on_every_dark_background
    css = ScssCompiler.compile
    doc = Nokogiri::HTML(render(EVERY_COMPONENT))

    { 'body' => 'body', '.wrapper-inner' => 'p', '.container' => 'p', '.callout-inner' => '.callout-inner',
      '.info-box-inner' => '.info-box-inner' }.each do |panel, text|
      colors = [dark(doc, text, 'color', css), dark(doc, panel, 'background', css)]

      assert_operator contrast(*colors), :>=, 4.5, "#{panel}: #{colors}"
    end
  end

  def test_dark_colors_of_the_surface_and_of_the_info_box_rule
    css = host('$am-dark-surface: #070707, $am-dark-muted: #080808')
    doc = Nokogiri::HTML.fragment(render('<container><info-box>x</info-box></container>'))

    assert_equal '#070707', dark(doc, '.container', 'background', css)
    assert_equal '#070707', dark(Nokogiri::HTML.fragment(render('<wrapper>x</wrapper>')), '.wrapper-inner', 'background', css)
    assert_equal '#080808', dark(doc, '.info-box-inner', 'border-left', css)
  end

  def test_headings_follow_their_font_token
    ActiveMail.tokens.font(:heading, 'Georgia, serif')

    assert_match(/^h1,\s*h2,\s*h3,\s*h4,\s*h5,\s*h6\s*\{\s*font-family: Georgia, serif/, ScssCompiler.compile)
  end

  private

  # https://www.w3.org/TR/WCAG22/#dfn-contrast-ratio
  def contrast(*colors)
    darker, lighter = colors.map { |color| luminance(color) }.sort
    (lighter + 0.05) / (darker + 0.05)
  end

  def luminance(color)
    channels = color.scan(/\h{2}/).map do |hex|
      value = hex.hex / 255.0
      value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
    end
    channels.zip([0.2126, 0.7152, 0.0722]).sum { |channel, weight| channel * weight }
  end

  # Every dark declaration is `!important`: the most specific selector wins, then the last one.
  def dark(doc, target, property, css)
    node = doc.at_css(target)
    matching = dark_declarations(css, property).select { |selector, _| doc.css(selector).include?(node) }
    matching.each_with_index.max_by { |(selector, _), index| [selector.count('.'), selector.split.size, index] }&.first&.last
  end

  def dark_declarations(css, property)
    rules = css.scan(/@media \(prefers-color-scheme: dark\) \{.*?\n\}/m).join.scan(/^\s*([^@{}]+?)\s*\{([^{}]*)\}/)
    rules.flat_map do |list, body|
      color = body[/(?<![\w-])#{property}(?:-color)?: (\S+) !important/, 1]
      color ? list.split(/,\s*/).product([color]) : []
    end
  end
end
