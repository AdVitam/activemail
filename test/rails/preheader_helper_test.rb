# frozen_string_literal: true

require 'test_helper'
require 'support/layout_renderer'

class PreheaderHelperTest < ActiveMailTest
  FILLER = "\u034F\u200C\u00A0\u2007"
  LAST_FILLER = "\u00AD"

  def test_text_is_escaped
    assert_includes preheader('<b>Tom</b> & Léa'), '>&lt;b&gt;Tom&lt;/b&gt; &amp; Léa'
  end

  def test_filler_completes_a_short_text_and_only_that
    assert_equal "#{'a' * 98}#{FILLER * 2}#{LAST_FILLER * 2}", text('a' * 98)
    assert_equal 'a' * 150, text('a' * 150)
  end

  # `content_for` hands over escaped text.
  def test_an_escaped_text_counts_as_it_reads
    raw = "l'avis d'\u00E9t\u00E9 & l'automne"

    assert_equal text(raw), text(ERB::Util.html_escape(raw))
    assert_includes text(raw), "#{raw}#{FILLER * (100 - raw.length)}\u00AD"
  end

  # Clients drop some of these: none of them hides the text everywhere.
  def test_every_way_to_hide_the_text_is_used
    style = Nokogiri::HTML.fragment(preheader('Tom')).at_css('div')['style']

    assert_equal %w[display:none visibility:hidden mso-hide:all font-size:1px line-height:1px max-height:0 max-width:0 opacity:0 overflow:hidden], style.split(';')
  end

  private

  def preheader(text)
    ActionView::Base.empty.extend(ActiveMail::PreheaderHelper).activemail_preheader(text)
  end

  def text(value)
    Nokogiri::HTML.fragment(preheader(value)).text
  end
end
