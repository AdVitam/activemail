# frozen_string_literal: true

require 'test_helper'
require 'support/scss_compiler'

class InfoBoxTest < ActiveMailTest
  def test_basic_info_box_carries_no_inline_paint
    assert_renders(
      '<info-box>note</info-box>',
      <<~HTML
        <table class="info-box" style="width:100%;" role="presentation" border="0" cellpadding="0" cellspacing="0"><tbody><tr>
          <td class="info-box-inner">note</td>
        </tr></tbody></table>
      HTML
    )
  end

  def test_author_class_and_style_go_to_the_painted_cell
    assert_renders(
      '<info-box class="alert" style="background-color:#ffeeee" id="note" data-x="1">note</info-box>',
      <<~HTML
        <table class="info-box" id="note" data-x="1" style="width:100%;" role="presentation" border="0" cellpadding="0" cellspacing="0"><tbody><tr>
          <td class="alert info-box-inner" style="background-color:#ffeeee;">note</td>
        </tr></tbody></table>
      HTML
    )
  end

  def test_author_background_beats_the_stylesheet
    assert_equal '#ffeeee', inlined('<info-box style="background-color:#ffeeee">n</info-box>').at_css('td.info-box-inner')['bgcolor']
  end

  def test_falls_back_to_page_palette
    ActiveMail.tokens.load(color: { background: '#fafafa', border: '#445566', text: '#111111' })
    cell = inlined('<info-box>note</info-box>').at_css('td.info-box-inner')
    style = cell['style']

    assert_equal '#fafafa', cell['bgcolor']
    assert_includes style, 'border-left-color: #445566'
    assert_includes style, 'color: #111111'
  end

  def test_box_scoped_tokens_override_page_palette
    ActiveMail.tokens.load(
      color: { background: '#ffffff', info_box_background: '#fff7ef', info_box_border: '#2c666e', info_box_text: '#2c666e' },
      radius: { box: '8px' }
    )
    cell = inlined('<info-box>note</info-box>').at_css('td.info-box-inner')
    style = cell['style']

    assert_equal '#fff7ef', cell['bgcolor']
    assert_includes style, 'border-left-color: #2c666e'
    assert_includes style, 'color: #2c666e'
    assert_includes style, 'border-radius: 8px'
  end

  def test_nested_cells_do_not_inherit_the_box_paint
    link = inlined('<info-box><cta href="#">Go</cta></info-box>').at_css('table.cta')

    refute(link.css('td').any? { |cell| cell['style'].to_s.include?('border-left') })
  end

  # The grid subtracts this inset from the columns nested in the box.
  def test_horizontal_inset_matches_the_stylesheet
    ActiveMail.tokens.spacing(:md, '20px')
    style = inlined('<info-box>note</info-box>').at_css('td.info-box-inner')['style']
    padding = style[/padding: (\d+)px/, 1].to_i
    border = style[/border-left-width: (\d+)px/, 1].to_i

    assert_equal 45, (2 * padding) + border
    assert_equal 45, ActiveMail::Components::InfoBox.new(ActiveMail::Core.new).horizontal_inset
  end

  private

  def inlined(source)
    html = "<html><head><style>#{ScssCompiler.compile}</style></head><body>#{render(source)}</body></html>"
    Nokogiri::HTML(ActiveMail::Inliner::Premailer.new.inline(html))
  end
end
