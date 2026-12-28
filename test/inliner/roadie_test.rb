# frozen_string_literal: true

require 'test_helper'

class RoadieInlinerTest < ActiveMailTest
  def setup
    super
    require 'roadie'
  rescue LoadError
    skip 'roadie not installed'
  end

  def test_inlines_style_into_attribute
    output = ActiveMail::Inliner::Roadie.new.inline('<style>p{color:red}</style><p>x</p>')

    assert_match(/<p[^>]*style="[^"]*color:\s*red/i, output)
  end

  def test_strips_important_from_style_attributes_only
    output = ActiveMail::Inliner::Roadie.new.inline('<style>p{color:red !important}@media (max-width:480px){p{color:blue !important}}</style><p>x !important</p>')

    style = output[/<p style="([^"]*)"/, 1]
    assert_match(/color:\s*red/, style)
    refute_includes style, '!important'
    assert_match(/color:\s*blue !important/, output)
    assert_includes output, '>x !important</p>'
  end

  def test_strips_important_inside_conditional_comments
    output = ActiveMail::Inliner::Roadie.new.inline('<div><!--[if mso]><p style="color:red !important">a</p><![endif]--></div>')

    assert_includes output, '<!--[if mso]><p style="color:red">a</p><![endif]-->'
  end
end
