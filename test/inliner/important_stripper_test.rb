# frozen_string_literal: true

require 'test_helper'
require 'activemail/inliner/important_stripper'

class ImportantStripperTest < ActiveMailTest
  def test_strips_every_declaration_of_double_and_single_quoted_attributes
    assert_strips '<p style="color: red !important; margin: 0!important">x</p>', '<p style="color: red; margin: 0">x</p>'
    assert_strips "<p class='a' style='color:red ! important ;'>x</p>", "<p class='a' style='color:red ;'>x</p>"
  end

  def test_matches_the_attribute_name_and_keyword_in_any_case
    assert_strips '<TD STYLE="width:1px !IMPORTANT"/>', '<TD STYLE="width:1px"/>'
    assert_strips %(<td\n  style = "width:1px\n!Important" >x</td>), %(<td\n  style = "width:1px" >x</td>)
  end

  def test_leaves_style_and_script_blocks_alone
    assert_unchanged '<style type="text/css">p{color:red !important}</style>'
    assert_unchanged '<STYLE>a::after{content:\'<p style="x !important">\'}</STYLE>'
  end

  def test_leaves_text_alone
    assert_unchanged '<p>very !important;</p>'
    assert_unchanged '<p>write style="color:red !important" or style=\'a !important\'</p>'
    assert_unchanged '<p>a &lt;p style="color:red !important"&gt;</p>'
  end

  def test_leaves_other_attributes_alone
    assert_unchanged '<p data-style="a !important">x</p>'
    assert_unchanged %(<img title="style='a !important'" alt='style="b !important"'>)
    assert_unchanged '<a title="> <p style=\'a !important\'>" href="/x?y=!important;">x</a>'
  end

  def test_keeps_quoted_font_names
    assert_strips %(<p style="font-family:'A B' !important">x</p>), %(<p style="font-family:'A B'">x</p>)
  end

  def test_cleans_only_style_attributes_inside_conditional_comments
    assert_strips '<!--[if mso]><style>p{a:b !important}</style><v:rect style="a:b !important">!important;</v:rect><![endif]-->',
                  '<!--[if mso]><style>p{a:b !important}</style><v:rect style="a:b">!important;</v:rect><![endif]-->'
  end

  def test_cleans_content_revealed_outside_outlook
    assert_strips '<!--[if !mso]><!--><p style="a:b !important">x</p><!--<![endif]-->',
                  '<!--[if !mso]><!--><p style="a:b">x</p><!--<![endif]-->'
  end

  def test_leaves_html_without_important_unchanged
    assert_unchanged '<p style="color:red">x</p>'
  end

  private

  def assert_strips(html, expected)
    assert_equal expected, ActiveMail::Inliner::ImportantStripper.call(html)
  end

  def assert_unchanged(html)
    assert_strips html, html
  end
end
