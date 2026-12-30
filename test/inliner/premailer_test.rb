# frozen_string_literal: true

require 'test_helper'

class PremailerInlinerTest < ActiveMailTest
  # Counts only the scratch parser the cache uses on a miss, not the replaying CachedParser.
  module ParseCounter
    class << self
      attr_accessor :count
    end

    def add_block!(...)
      ParseCounter.count += 1 if instance_of?(::CssParser::Parser)
      super
    end
  end

  STYLE = '<style>p{color:red}.a{margin:0 auto}@media (max-width:480px){p{color:blue}}</style>'

  def setup
    super
    ActiveMail::Inliner::Premailer.new.inline('<p>warm</p>')
    ::CssParser::Parser.prepend(ParseCounter) unless ::CssParser::Parser < ParseCounter
    ParseCounter.count = 0
    document.rule_sets.clear
  end

  def test_inlines_style_into_attribute
    output = ActiveMail::Inliner::Premailer.new.inline('<style>p{color:red}</style><p>x</p>')

    assert_match(/<p[^>]*style="[^"]*color:\s*red/i, output)
  end

  def test_bgcolor_attributes_get_six_digit_colors
    output = ActiveMail::Inliner::Premailer.new.inline('<style>td{background-color:#fab}</style><table><tr><td>x</td></tr></table>')

    assert_includes output, 'bgcolor="#ffaabb"'
  end

  def test_a_translucent_background_is_not_delivered_as_an_opaque_one
    ['rgb(0 0 0 / 10%)', 'rgb(10, 20, 30)'].each do |color|
      output = ActiveMail::Inliner::Premailer.new.inline("<style>td{background-color:#{color}}</style><table><tr><td>x</td></tr></table>")

      assert_includes output, "background-color: #{color}"
      refute_includes output, 'bgcolor'
    end
  end

  def test_parses_the_stylesheet_once_for_many_renders
    inliner = ActiveMail::Inliner::Premailer.new
    5.times { |i| inliner.inline("#{STYLE}<p class=\"a\">#{i}</p>") }

    assert_equal 1, ParseCounter.count
    assert_equal 1, document.rule_sets.size
  end

  def test_a_different_stylesheet_is_parsed_separately
    inliner = ActiveMail::Inliner::Premailer.new
    inliner.inline("#{STYLE}<p>a</p>")
    inliner.inline('<style>p{color:green}</style><p>b</p>')

    assert_equal 2, ParseCounter.count
  end

  def test_output_matches_a_plain_premailer_run_without_its_formatting
    html = "<html><head>#{STYLE}</head><body><p class=\"a\">Hi</p><a href=\"/x\" style=\"color:#fff\">link</a></body></html>"
    plain = ::Premailer.new(html, with_html_string: true, warn_level: ::Premailer::Warnings::NONE).to_inline_css.delete("\n")
    inliner = ActiveMail::Inliner::Premailer.new

    2.times { assert_equal plain, inliner.inline(html).delete("\n") }
  end

  def test_strips_important_from_style_attributes_only
    css = '<style>p{color:red !important}@media (max-width:480px){p{color:blue !important}}</style>'
    output = ActiveMail::Inliner::Premailer.new.inline("<html><head>#{css}</head><body><p style=\"margin:0 !important\">x !important</p></body></html>")

    style = output[/<p style="([^"]*)"/, 1]
    assert_match(/color:\s*red/, style)
    assert_match(/margin:\s*0/, style)
    refute_includes style, '!important'
    assert_match(/color:\s*blue !important/, output)
    assert_includes output, '>x !important</p>'
  end

  def test_rules_for_another_medium_than_the_screen_are_not_inlined
    ['print', 'only print', 'PRINT', 'speech', 'print, speech', 'print,speech', 'not screen', 'not all'].each do |media|
      output = ActiveMail::Inliner::Premailer.new.inline("<html><head><style>@media #{media}{p{display:none}}</style></head><body><p>x</p></body></html>")

      assert_includes output, '<p>x</p>', media
      assert_match(/@media #{media[/print|speech|only print|not \w+/i]} and \(min-width: 0\)/i, output[%r{<style.*</style>}m], media)
    end
  end

  def test_a_minified_list_of_media_queries_is_delivered_query_by_query
    css = '@media only screen and (max-width:600px),print{p{display:none}}'
    output = ActiveMail::Inliner::Premailer.new.inline("<html><head><style>#{css}</style></head><body><p>x</p></body></html>")

    assert_includes output, '<p>x</p>'
    assert_equal ['only screen and (max-width:600px)', 'print'], output.scan(/@media ([^{]+?) \{/).flatten.sort
  end

  def test_the_media_attribute_of_a_style_block_limits_its_rules
    { 'print' => 'print and (min-width: 0)', 'not screen' => 'not screen and (min-width: 0)', '(prefers-color-scheme: dark)' => '(prefers-color-scheme: dark)',
      'screen and (max-width: 600px)' => 'screen and (max-width: 600px)' }.each do |media, query|
      output = ActiveMail::Inliner::Premailer.new.inline("<html><head><style media=\"#{media}\">b > i{color:#fff}</style></head><body><b><i>x</i></b></body></html>")

      assert_includes output, '<i>x</i>', media
      assert_match(/@media #{Regexp.escape(query)} \{\s*b > i \{/, output, media)
    end
  end

  def test_rules_wrapped_in_an_html_comment_survive_the_media_attribute
    inline = ->(media) { ActiveMail::Inliner::Premailer.new.inline("<style media=\"#{media}\"><!-- p{color:red} --></style><p>x</p>") }

    assert_match(/<p style="color: red;?">/, inline.call('screen'))
    assert_match(/@media \(max-width: 600px\) \{\s*p \{\s*color: red/, inline.call('(max-width: 600px)'))
  end

  def test_a_style_block_for_another_medium_that_holds_a_media_query_is_delivered_as_written
    css = '@media (min-width: 1px){p{margin:0}}p{color:red}b > i{color:red}'
    ['print', '(max-width: 600px)'].each do |media|
      output = ActiveMail::Inliner::Premailer.new.inline("<html><head><style media=\"#{media}\">#{css}</style></head><body><p>x</p></body></html>")

      assert_includes output, '<p>x</p>', media
      assert_equal([media, css], Nokogiri::HTML(output).css('style').flat_map { |style| [style['media'], style.text] })
    end
  end

  def test_a_style_block_for_the_screen_that_holds_a_media_query_is_inlined
    ['screen', 'only screen', 'all', '', 'print, screen'].each do |media|
      css = '@media (max-width: 600px){p{margin:0}}p{color:red}'
      output = ActiveMail::Inliner::Premailer.new.inline("<html><head><style media=\"#{media}\">#{css}</style></head><body><p>x</p></body></html>")

      assert_match(/<p style="color: red;?">/, output, media)
      assert_match(/@media \(max-width: 600px\) \{\s*p \{\s*margin: 0/, output, media)
    end
  end

  def test_an_xhtml_doctype_keeps_the_styles_readable
    doctype = '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">'
    styles = '<style>@media (max-width: 600px){body > p{color:red}}</style><style data-premailer="ignore">a > b{color:red}</style>'
    output = ActiveMail::Inliner::Premailer.new.inline("#{doctype}<html><head>#{styles}</head><body><p>x</p></body></html>")

    assert_operator output, :start_with?, doctype
    assert_includes output, 'body > p {'
    assert_includes output, 'a > b{color:red}'
  end

  def test_a_selector_list_inside_a_pseudo_class_is_not_split
    inline = ->(css) { ActiveMail::Inliner::Premailer.new.inline("<html><head><style>#{css}</style></head><body><p class=\"b\">x</p><i>y</i></body></html>") }

    assert_includes inline.call('p:not(.a, .b, .c){color:red}'), '<p class="b">x</p>'
    assert_includes inline.call('@media (max-width: 600px){p:not(.a, .b, .c), i{color:red}}'), 'p:not(.a, .b, .c) {'
    assert_match(/<i style="color: red;?">/, inline.call('p:is(.a, :not(.c, .d), .e), i{color:red}'))
  end

  def test_a_comma_in_an_attribute_selector_does_not_split_it
    inline = ->(css) { ActiveMail::Inliner::Premailer.new.inline("<html><head><style>#{css}</style></head><body><p title=\"x, y\">x</p></body></html>") }

    assert_match(/<p title="x, y" style="color: red;?">/, inline.call('p[title="x, y"]{color:red}'))
    assert_match(/p\[style\*="roboto, arial"\] \{/i, inline.call('@media (max-width: 600px){p[style*="Roboto, Arial"]{color:red}}'))
  end

  def test_a_style_block_with_a_media_attribute_keeps_its_accents_in_a_fragment
    inline = ->(attribute) { ActiveMail::Inliner::Premailer.new.inline("<style#{attribute}>p{font-family:\"Écol\"}</style><p>x</p>").b }

    assert_includes inline.call(' media="screen"'), 'Écol'.b
    assert_equal inline.call(''), inline.call(' media="screen"')
  end

  def test_a_style_block_for_the_screen_is_inlined
    ['screen', 'all', '', ' '].each do |media|
      output = ActiveMail::Inliner::Premailer.new.inline("<style media=\"#{media}\">p{color:red}</style><p>x</p>")

      assert_match(/<p style="color: red;?">/, output, media)
    end
  end

  def test_rules_for_the_screen_are_inlined
    ['screen', 'all', 'print, screen', 'print,screen'].each do |media|
      output = ActiveMail::Inliner::Premailer.new.inline("<style>@media #{media}{p{color:red}}</style><p>x</p>")

      assert_match(/<p style="color: red;?">/, output, media)
    end
  end

  # css_parser never reads conditional comments, so only the stripper can clean them.
  def test_strips_important_inside_conditional_comments
    output = ActiveMail::Inliner::Premailer.new.inline('<div><!--[if mso]><p style="color:red !important">a</p><![endif]--></div>')

    assert_includes output, '<!--[if mso]><p style="color:red">a</p><![endif]-->'
  end

  def test_parses_the_stylesheet_once_when_it_uses_important
    inliner = ActiveMail::Inliner::Premailer.new
    3.times { inliner.inline('<style>p{color:red !important}</style><p>x</p>') }

    assert_equal 1, ParseCounter.count
  end

  def test_cache_is_bounded
    inliner = ActiveMail::Inliner::Premailer.new
    (ActiveMail::Inliner::Premailer::Document::RuleSetCache::LIMIT + 4).times { |i| inliner.inline("<style>p{width:#{i}px}</style><p>x</p>") }

    assert_equal ActiveMail::Inliner::Premailer::Document::RuleSetCache::LIMIT, document.rule_sets.size
  end

  private

  def document
    ActiveMail::Inliner::Premailer::Document
  end
end
