# frozen_string_literal: true

require 'test_helper'
require 'minitest/mock'
require 'support/scss_compiler'
require 'fileutils'
require 'tmpdir'
# ActionView 7.1 references URI without requiring it (NameError on Ruby 3.3+ outside a full Rails app).
require 'uri'
require 'action_view'
require 'action_view/base'
require 'activemail/rails/template_handler'
require 'activemail/asset_pipeline'
require File.expand_path('../app/helpers/active_mail/styles_helper', __dir__)

# Render-validation harness: compiles the shipped framework SCSS and validates the
# *rendered + inlined* output, so the styling/inlining regressions (gutter
# overflow, dead collapse selector, container_width divergence, un-inlined
# framework CSS) can't recur. The structural ScssFrameworkTest guards the source;
# this one proves the compiled CSS behaves once rendered through Premailer.
class ScssRenderHarnessTest < ActiveMailTest
  ENGINE_VIEWS = File.expand_path('../app/views', __dir__)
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

  # (c) end-to-end: transpile the sample in the default layout, run it through the Premailer
  # adapter, and assert the framework CSS lands inline on every column, header and footer included.
  def test_delivered_email_has_framework_css_inlined
    columns = delivered(rendered_email).css('td.columns')

    refute_empty columns, 'no columns rendered — layout/helper did not produce inlinable markup'
    assert(columns.all? { |column| column['style'].include?('padding-left:') })
  end

  def test_outer_gutter_is_inlined_on_the_edge_columns_only
    first, last = delivered(rendered_email).css('.columns').select { |column| %w[A B].include?(column.text) }

    assert_equal [16, 8], gutters(first)
    assert_equal [8, 16], gutters(last)
  end

  def test_container_gutter_follows_the_token
    ActiveMail.tokens.spacing(:container_gutter, '0px')

    assert_equal [0, 0], gutters(delivered(rendered_email(sample: '<columns id="x">x</columns>', css: ScssCompiler.compile)).at_css('#x'))
  end

  def test_nested_columns_do_not_repeat_the_outer_gutter
    nested = '<row><columns><row><columns large="6" id="a">a</columns><columns large="6" id="b">b</columns></row></columns></row>'
    doc = delivered(rendered_email(sample: nested))

    assert_equal [0, 8], gutters(doc.at_css('#a'))
    assert_equal [8, 0], gutters(doc.at_css('#b'))
  end

  def test_a_collapsed_row_has_no_gutter
    doc = delivered(rendered_email(sample: '<row class="collapse"><columns id="a">a</columns></row>'))

    assert_equal [0, 0], gutters(doc.at_css('#a'))
  end

  def test_a_host_class_overrides_the_gutters_without_important
    css = "#{@css}\n.quote { padding: 16px 20px; }"
    doc = delivered(rendered_email(sample: '<row><columns class="quote" id="a">a</columns></row>', css: css))

    assert_equal [20, 20], gutters(doc.at_css('#a'))
  end

  # Formatting whitespace between two inline-block boxes would wrap the line.
  def test_columns_stay_glued_after_inlining
    ['', '<!DOCTYPE html>', XHTML_DOCTYPE].each do |doctype|
      output = inline("#{doctype}<html><head></head><body>#{render(SAMPLE)}</body></html>")

      assert_equal 1, output.scan('</div><!--[if mso]></td><![endif]--><!--[if mso]><td').size, doctype
    end
  end

  private

  # The real default layout, so the assertions fail if the layout or the helper stops emitting the <style> block.
  def rendered_email(sample: SAMPLE, css: @css)
    ActiveMail::AssetPipeline.stub(:current, FakeAssets.new(css)) do
      Dir.mktmpdir do |dir|
        views = File.join(dir, 'views')
        FileUtils.mkdir_p(File.join(views, 'mailers'))
        FileUtils.cp_r(File.join(ENGINE_VIEWS, 'layouts'), views)
        File.write(File.join(views, 'mailers', 'sample.html.inky-erb'), sample)

        lookup = ActionView::LookupContext.new([views])
        view = ActionView::Base.with_empty_template_cache.new(lookup, {}, nil)
        view.extend(ActiveMail::StylesHelper, MessageStub)

        view.render(template: 'mailers/sample', layout: 'layouts/activemail/mailer')
      end
    end
  end

  def inline(html)
    ActiveMail::Inliner::Premailer.new.inline(html)
  end

  def delivered(html)
    Nokogiri::HTML(inline(html))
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
