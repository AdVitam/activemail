# frozen_string_literal: true

require 'test_helper'
require 'support/layout_renderer'
require 'support/scss_compiler'

# Render-validation harness: compiles the shipped framework SCSS and validates the
# *rendered + inlined* output, so the styling/inlining regressions (gutter
# overflow, dead collapse selector, container_width divergence, un-inlined
# framework CSS) can't recur. The structural ScssFrameworkTest guards the source;
# this one proves the compiled CSS behaves once rendered through Premailer.
class ScssRenderHarnessTest < ActiveMailTest
  include LayoutRenderer

  SAMPLE = '<row><columns large="6">A</columns>' \
           '<columns large="6">B</columns></row>'

  XHTML_DOCTYPE = '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">'

  def setup
    super
    @css = ScssCompiler.compile
  end

  # (a) compiles without syntax/selector errors and yields the key selectors.
  def test_framework_compiles_to_css
    assert_includes @css, '.container'
    assert_includes @css, '.columns'
    refute_empty @css
  end

  # (b) invariant: .container width tracks config.container_width through the bridge.
  def test_container_width_tracks_ruby_config
    assert_match(/max-width:\s*600px/, css_block('.container'))

    ActiveMail.configuration.container_width = 480
    css = ScssCompiler.compile

    assert_match(/max-width:\s*480px/, css_block('.container', css))
    refute_match(/max-width:\s*600px/, css_block('.container', css))
  end

  # (b) invariant: dark-mode rules are present (dual strategy survives compilation).
  def test_dark_mode_rules_present
    assert_includes @css, 'prefers-color-scheme: dark'
    assert_includes @css, '[data-ogsc]'
  end

  # (c) end-to-end: deliver the sample in the default layout and assert the framework CSS lands inline on every column, header and footer included.
  def test_delivered_email_has_framework_css_inlined
    columns = delivered.css('td.columns')

    refute_empty columns, 'no columns rendered — layout/helper did not produce inlinable markup'
    assert(columns.all? { |column| column['style'].include?('padding-left:') })
  end

  # Structure tables and cells inherit it: repeating it on each of them was a third of the HTML.
  def test_font_family_is_inlined_only_where_inheritance_restarts
    styled = delivered.css('body [style*="font-family"], body[style*="font-family"]')

    assert_equal %w[body container columns].to_set, styled.flat_map { |node| node['class'].split & %w[body container columns] }.to_set
    assert_empty(styled.reject { |node| node['class'].split.intersect?(%w[body container columns]) })
  end

  def test_the_text_color_survives_a_dropped_body
    assert_equal '#1a1a1a', inherited_color(delivered.at_css('.columns'), below: 'body')
  end

  def test_the_text_color_reaches_a_body_without_the_class
    doc = Nokogiri::HTML(ActiveMail::Inliner::Premailer.new.inline("<html><head><style>#{@css}</style></head><body><p>x</p></body></html>"))

    assert_equal '#1a1a1a', inherited_color(doc.at_css('p'))
  end

  # A centred parent, such as a <center> or an aligned cell, does not centre the text of a column.
  def test_the_text_of_a_column_is_aligned_left
    assert_equal ['left'], delivered.css('.columns').map { |column| column['align'] }.uniq
  end

  def test_the_text_color_leaves_the_color_of_a_wrapper
    sample = '<wrapper class="footer"><container><row><columns id="a">a</columns></row></container></wrapper>' \
             '<wrapper style="color:#eeeeee"><container><row><columns id="b">b</columns></row></container></wrapper>'
    doc = delivered(sample: sample, css: "#{@css}\n.footer { color: #ffffff; }")

    assert_equal '#ffffff', inherited_color(doc.at_css('#a'))
    assert_equal '#eeeeee', inherited_color(doc.at_css('#b'))
  end

  def test_only_an_image_with_a_width_gets_an_automatic_height
    doc = delivered(sample: '<columns><img src="a.png" width="100" height="40" id="a"><img src="b.png" height="40" id="b"></columns>')

    assert_includes doc.at_css('#a')['style'], 'height: auto'
    refute_includes doc.at_css('#b')['style'], 'height'
  end

  def test_outer_gutter_is_inlined_on_the_edge_columns_only
    first, last = delivered.css('.columns').select { |column| %w[A B].include?(column.text) }

    assert_equal [16, 8], gutters(first)
    assert_equal [8, 16], gutters(last)
  end

  def test_container_gutter_follows_the_token
    ActiveMail.tokens.spacing(:container_gutter, '0px')

    assert_equal [0, 0], gutters(delivered(sample: '<columns id="x">x</columns>', css: ScssCompiler.compile).at_css('#x'))
  end

  def test_nested_columns_do_not_repeat_the_outer_gutter
    nested = '<row><columns><row><columns large="6" id="a">a</columns><columns large="6" id="b">b</columns></row></columns></row>'
    doc = delivered(sample: nested)

    assert_equal [0, 8], gutters(doc.at_css('#a'))
    assert_equal [8, 0], gutters(doc.at_css('#b'))
  end

  def test_a_collapsed_row_has_no_gutter
    doc = delivered(sample: '<row class="collapse"><columns id="a">a</columns></row>')

    assert_equal [0, 0], gutters(doc.at_css('#a'))
  end

  def test_a_host_class_overrides_the_gutters_without_important
    css = "#{@css}\n.quote { padding: 16px 20px; }"
    doc = delivered(sample: '<row><columns class="quote" id="a">a</columns></row>', css: css)

    assert_equal [20, 20], gutters(doc.at_css('#a'))
  end

  # Formatting whitespace between two inline-block boxes would wrap the line.
  def test_columns_stay_glued_after_inlining
    ['', '<!DOCTYPE html>', XHTML_DOCTYPE].each do |doctype|
      output = ActiveMail::Inliner::Premailer.new.inline("#{doctype}<html><head></head><body>#{render(SAMPLE)}</body></html>")

      assert_equal 1, output.scan('</div><!--[if mso]></td><![endif]--><!--[if mso]><td').size, doctype
    end
  end

  private

  # The real default layout, so the assertions fail if the layout or the helper stops emitting the <style> block.
  def delivered(sample: SAMPLE, css: @css)
    Nokogiri::HTML(render_layout(view: sample, css: css))
  end

  def inherited_color(node, below: 'html')
    ancestors = [node, *node.ancestors].take_while { |ancestor| ancestor.name != below }
    ancestors.filter_map { |ancestor| ancestor['style'].to_s[/(?<![\w-])color:\s*([^;]+)/, 1] }.first
  end

  def gutters(cell)
    rules = CssParser::RuleSet.new(block: cell['style'])
    rules.expand_shorthand!
    %w[padding-left padding-right].map { |property| rules[property].to_i }
  end

  def css_block(selector, css = @css)
    css[/#{Regexp.escape(selector)}\s*\{[^}]*\}/m].to_s
  end
end
