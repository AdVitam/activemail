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

  private

  def preheader(text)
    ActionView::Base.empty.extend(ActiveMail::PreheaderHelper).activemail_preheader(text)
  end

  def text(value)
    Nokogiri::HTML.fragment(preheader(value)).text
  end
end
