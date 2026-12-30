# frozen_string_literal: true

require 'test_helper'
require 'activemail/quality'
require 'support/layout_renderer'
require 'support/scss_compiler'

class DocumentLayoutTest < ActiveMailTest
  include LayoutRenderer

  LIGHT_ONLY = '@use "activemail/activemail" with ($am-dark-enabled: false);'
  VIEW = '<row><columns>BODY_CONTENT</columns></row>'

  def test_default_layout_renders_head_and_footer_partials
    html = deliver

    assert_includes html, 'BODY_CONTENT'
    assert_equal 1, html.scan('class="container"').size
    assert_equal 2, html.scan('class="spacer"').size
    assert_includes html, 'class="h-line"'
    refute_includes html, '<link'
  end

  def test_document_is_a_single_standards_mode_document
    html = deliver

    assert_match(/\A<!DOCTYPE html>\s*<html /i, html)
    assert_equal 1, html.scan(/<html[\s>]/).size
    assert_equal 'body', document(html).at_css('body')['class']
  end

  def test_the_delivered_document_passes_the_guard_and_fits_a_phone
    html = deliver

    assert_empty ActiveMail::Quality::Guard.new.violations(html)
    assert_equal 'width=device-width, initial-scale=1', document(html).at_css('meta[name=viewport]')&.[]('content')
  end

  def test_the_document_is_in_the_locale_of_the_email
    I18n.stub(:locale, :fr) do
      doc = document(deliver)

      assert_equal %w[fr fr], [doc.at_css('html')['lang'], doc.at_css('div.body')['lang']]
    end
  end

  def test_document_is_titled_with_the_subject
    assert_equal MessageStub::SUBJECT, document(deliver).title
  end

  def test_a_host_layout_titles_the_document
    layout = '<%= render layout: "layouts/activemail/document", locals: { title: "Mine" } do %><%= yield %><% end %>'
    doc = document(render_layout(view: VIEW, css: ScssCompiler.compile, layout: 'layouts/host', templates: { 'layouts/host.html.inky-erb' => layout }))

    assert_equal 'Mine', doc.title
    assert_includes doc.at_css('div.body').text, 'BODY_CONTENT'
  end

  def test_raises_when_the_framework_stylesheet_is_unreadable
    error = assert_raises(ActionView::Template::Error) { render_layout(view: VIEW, css: nil) }

    assert_instance_of ActiveMail::StylesheetNotFound, error.cause
  end

  def test_the_encoding_mark_of_a_minified_stylesheet_does_not_void_its_first_rule
    ["\uFEFF", '@charset "UTF-8";', "\uFEFF@charset \"utf-8\";"].each do |mark|
      html = render_layout(view: '<row><columns class="note">x</columns></row>', css: "#{mark}.note{color:#123456}.other::after{content:\"é\"}")

      assert_match(/color: #123456/, document(html).at_css('.note')['style'].to_s, mark)
    end
  end

  def test_the_encoding_mark_of_the_second_stylesheet_does_not_void_its_first_rule
    assets = Object.new
    def assets.read(path) = path == 'second.css' ? "\uFEFF.note{color:#123456}" : '.other{color:#654321}'
    layout = '<%= render layout: "layouts/activemail/document", locals: { stylesheets: %w[first second] } do %><%= yield %><% end %>'
    html = render_layout(view: '<row><columns class="note">x</columns></row>', assets: assets,
                         layout: 'layouts/host', templates: { 'layouts/host.html.inky-erb' => layout })

    assert_match(/color: #123456/, document(html).at_css('.note')['style'].to_s)
  end

  def test_the_last_stylesheet_wins_and_the_rules_of_the_view_win_over_them
    assets = Object.new
    def assets.read(path) = path == 'second.css' ? '.note{color:#222222;margin:2px}' : '.note{color:#111111;margin:1px}'
    layout = '<%= render layout: "layouts/activemail/document", locals: { stylesheets: %w[first second] } do %><%= yield %><% end %>'
    view = '<% content_for(:head) { tag.style(".note{margin:3px}") } %><row><columns class="note">x</columns></row>'
    html = render_layout(view: view, assets: assets, layout: 'layouts/host', templates: { 'layouts/host.html.inky-erb' => layout })

    style = document(html).at_css('.note')['style']

    assert_match(/color: #222222/, style)
    assert_match(/margin: 3px/, style)
  end

  def test_head_rules_the_inliner_must_not_touch_reach_the_client
    html = deliver
    head = document(html).at_css('head').to_html

    assert_match(/:root \{ color-scheme: light dark; supported-color-schemes: light dark;/, head)
    assert_match(/a\[x-apple-data-detectors\] \{ color: inherit !important/, head)
    assert_match(/-webkit-text-size-adjust: 100%; -ms-text-size-adjust: 100%/, head)
    refute_match(/<html[^>]*style=/, html)
  end

  def test_the_head_sets_what_apple_mail_and_outlook_need
    html = deliver
    document = document(html)

    assert document.at_css('head > meta[name="x-apple-disable-message-reformatting"]')
    # Outlook only reads the resolution of a high-DPI screen inside <noscript>, with both namespaces declared.
    assert_match(%r{\[if mso\]>\s*<noscript>.*<o:PixelsPerInch>96</o:PixelsPerInch>.*</noscript>}m, document.at_xpath('//head/comment()').text)
    assert_match(/<html[^>]* xmlns:v="urn:schemas-microsoft-com:vml"/, html)
    assert_match(/<html[^>]* xmlns:o="urn:schemas-microsoft-com:office:office"/, html)
  end

  def test_outlook_font_is_forced_from_its_token
    ActiveMail.tokens.font(:outlook, '"Trebuchet MS", sans-serif')
    comment = document(deliver).at_xpath('//head/comment()').text

    assert_match(/\A\[if mso\]>.*<!\[endif\]\z/m, comment)
    selectors = comment[/([^{}>]+)\{ font-family: "Trebuchet MS", sans-serif !important; \}/, 1].split(',').map(&:strip)

    assert_empty %w[body table td th div p a span li h1 h2 h3 h4 h5 h6] - selectors
  end

  def test_dark_mode_is_announced_and_delivered
    html = deliver

    assert_equal(['light dark'] * 2, color_scheme_metas(html))
    assert_includes html, 'prefers-color-scheme: dark'
    assert_includes html, '[data-ogsc]'
  end

  def test_dark_rules_of_a_minified_stylesheet_are_announced
    html = deliver(css: 'p{color:red}@media(prefers-color-scheme:dark){p{color:#fff!important}}')

    assert_equal(['light dark'] * 2, color_scheme_metas(html))
  end

  def test_disabled_dark_mode_leaves_no_trace
    html = deliver(css: ScssCompiler.compile(LIGHT_ONLY))

    assert_equal ['light only'] * 2, color_scheme_metas(html)
    assert_match(/:root \{ color-scheme: light only;/, html)
    refute_match(/dark|data-ogsc/, html)
  end

  def test_dark_rules_of_the_host_head_are_announced
    layout = <<~ERB
      <!DOCTYPE html>
      <html>
        <% content_for(:head) { tag.style("@media (prefers-color-scheme: dark) { p { color: #ffffff !important; } }".html_safe) } %>
        <%= render "layouts/activemail/document_head", stylesheets: ["host/emails"] %>
        <body><%= yield %></body>
      </html>
    ERB
    html = render_layout(view: VIEW, css: 'p { color: red; }', layout: 'layouts/host', templates: { 'layouts/host.html.inky-erb' => layout })

    assert_equal(['light dark'] * 2, color_scheme_metas(html))
  end

  # Outlook.com and the Outlook apps drop everything that follows `}}` in a <style> block.
  def test_delivered_styles_have_no_adjacent_braces
    compressed = Sass.compile_string(ScssCompiler.compile, style: :compressed).css
    assert_includes compressed, '}}'

    styles = document(deliver(css: compressed)).css('style')

    assert_equal 2, styles.size
    styles.each { |style| refute_includes style.text, '}}' }
  end

  def test_preheader_is_the_first_body_element
    html = deliver(view: "<% content_for(:preheader, 'Tom & Léa <3') %>#{VIEW}")
    preheader = document(html).at_css('body').first_element_child

    assert_match(/\ATom & Léa <3\u034F\u200C\u00A0\u2007/, preheader.text)
    assert_match(/display:\s*none/, preheader['style'])
    assert_match(/mso-hide:\s*all/, preheader['style'])
  end

  def test_a_partial_of_a_host_layout_fills_the_head_and_the_preheader
    templates = {
      'layouts/host.html.inky-erb' => '<%= render layout: "layouts/activemail/document" do %><%= render "layouts/banner" %><%= yield %><% end %>',
      'layouts/_banner.html.inky-erb' => '<% content_for(:preheader, "Preview") %><% content_for(:head) { tag.meta(name: "host") } %><p>banner</p>'
    }
    doc = document(render_layout(view: VIEW, css: ScssCompiler.compile, layout: 'layouts/host', templates: templates))

    assert_match(/\APreview/, doc.at_css('body').first_element_child.text)
    assert_equal 1, doc.css('head meta[name=host]').size
    assert_match(/\Abanner\s*BODY_CONTENT\z/, doc.at_css('div.body').text.strip)
  end

  def test_no_preheader_without_text
    assert_equal 'article', document(deliver).at_css('body').first_element_child['role']
    assert_equal 'article', document(deliver(view: "<% content_for(:preheader, ' ') %>#{VIEW}")).at_css('body').first_element_child['role']
  end

  def test_host_layout_reuses_the_head_with_its_own_stylesheets_and_title
    layout = <<~ERB
      <!DOCTYPE html>
      <html lang="fr">
        <% content_for(:head) { tag.meta(name: "host", content: "yes") } %>
        <%= render "layouts/activemail/document_head", title: "Mine", stylesheets: ["host/emails"] %>
        <body><%= yield %></body>
      </html>
    ERB
    requested = []
    assets = Object.new
    assets.define_singleton_method(:read) { |path| (requested << path) && 'p { color: red; }' }
    doc = document(render_layout(view: VIEW, assets: assets, layout: 'layouts/host', templates: { 'layouts/host.html.inky-erb' => layout }))

    assert_equal ['host/emails.css'], requested
    assert_equal 'Mine', doc.title
    assert_equal 'yes', doc.at_css('head meta[name=host]')['content']
  end

  private

  def deliver(view: VIEW, css: ScssCompiler.compile)
    render_layout(view: view, css: css)
  end

  def document(html)
    Nokogiri::HTML(html)
  end

  def color_scheme_metas(html)
    document(html).css('meta[name="color-scheme"], meta[name="supported-color-schemes"]').map { |meta| meta['content'] }
  end
end
