# frozen_string_literal: true

require 'test_helper'

class CalloutTest < ActiveMailTest
  def test_basic_callout
    assert_renders(
      '<callout>Callout</callout>',
      <<~HTML
        <table class="callout" style="width:100%;" role="presentation" border="0" cellpadding="0" cellspacing="0"><tbody><tr>
          <td class="callout-inner">Callout</td>
        </tr></tbody></table>
      HTML
    )
  end

  def test_callout_passes_through_attributes
    table = Nokogiri::HTML.fragment(render('<callout id="c" aria-label="note">C</callout>')).at_css('table')

    assert_equal 'c', table['id']
    assert_equal 'note', table['aria-label']
  end

  def test_layout_attributes_are_not_overridden_by_the_author
    assert_silent { render('<callout role="note" border="3">C</callout>') }
    table = Nokogiri::HTML.fragment(render('<callout role="note">C</callout>')).at_css('table')

    assert_equal 'presentation', table['role']
  end

  def test_callout_moves_author_classes_to_inner_only
    doc = Nokogiri::HTML.fragment(render('<callout class="primary">C</callout>'))

    assert_equal 'callout', doc.at_css('table')['class']
    assert_equal 'primary callout-inner', doc.at_css('td')['class']
  end
end

class NoHeaderCellTest < ActiveMailTest
  # Webmails restyle <th> (SFR paints the links in them) and screen readers announce them as headers.
  def test_no_component_emits_a_header_cell
    output = render(<<~INKY)
      <container><row><columns><callout>C</callout><h-line></h-line><spacer></spacer><info-box>I</info-box>
      <button href="#">B</button><menu><item href="#">M</item></menu></columns></row></container><wrapper>W</wrapper>
    INKY

    refute_includes output, '<th'
  end
end

class SpacerTest < ActiveMailTest
  def test_basic_spacer
    assert_renders(
      '<spacer size="10"></spacer>',
      <<~HTML
        <table class="spacer" style="width:100%;" role="presentation" border="0" cellpadding="0" cellspacing="0"><tbody><tr>
          <td height="10" style="font-size:10px;line-height:10px;mso-line-height-rule:exactly;">&nbsp;</td>
        </tr></tbody></table>
      HTML
    )
  end

  def test_default_size_is_16
    output = render('<spacer></spacer>')

    assert_includes output, 'height="16"'
  end

  def test_non_numeric_size_falls_back_to_default
    output = render('<spacer size="abc"></spacer>')

    assert_includes output, 'height="16"'
    refute_includes output, 'height="abc"'
  end

  def test_small_only
    output = render('<spacer size-sm="10"></spacer>')

    assert_includes output, 'spacer hide-for-large'
    refute_includes output, 'show-for-large'
  end

  def test_large_only
    output = render('<spacer size-lg="20"></spacer>')

    assert_equal(%w[20], Nokogiri::HTML.fragment(output).css('div.show-for-large td').map { |cell| cell['height'] })
    refute_includes output, 'hide-for-large'
  end

  def test_small_and_large_emit_two_tables
    output = render('<spacer size-sm="10" size-lg="20"></spacer>')

    assert_includes output, 'hide-for-large'
    assert_includes output, 'show-for-large'
    assert_equal 2, Nokogiri::HTML.fragment(output).css('table').size
  end

  def test_outlook_word_gets_the_large_spacer_only
    ['size-sm="10" size-lg="20"', 'size-lg="20"'].each do |sizes|
      word = word_view(render("<spacer #{sizes}></spacer>"))

      assert_equal(%w[20], word.css('td').map { |cell| cell['height'] }, sizes)
      assert_equal 'spacer', word.at_css('table')['class'], sizes
    end
  end

  # Premailer does not read the comments: a copy for Outlook alone would lose the styles of a class.
  def test_every_client_gets_the_class_styles_of_a_responsive_spacer
    source = '<spacer class="line" size-sm="10" size-lg="20"></spacer>'
    html = ActiveMail::Pipeline.call("<html><head><style>.line { background-color: #ff0000; }</style></head><body>#{source}</body></html>")

    assert_equal(%w[#ff0000 #ff0000], Nokogiri::HTML(html).css('table').map { |table| table['bgcolor'] })
    assert_equal(%w[#ff0000], word_view(html).css('table').map { |table| table['bgcolor'] })
  end

  def test_outlook_word_gets_nothing_from_a_mobile_only_spacer
    assert_empty word_view(render('<spacer size-sm="10"></spacer>')).css('table')
  end

  def test_a_plain_spacer_has_no_conditional_comment
    refute_includes render('<spacer size="10"></spacer>'), '<!--'
  end

  def test_mso_line_height_rule_present
    output = render('<spacer size="10"></spacer>')

    assert_includes output, 'mso-line-height-rule:exactly'
  end

  def test_copies_classes
    output = render('<spacer size="10" class="bgcolor"></spacer>')

    assert_includes output, 'bgcolor spacer'
  end

  def test_id_is_emitted_once_when_two_tables_are_rendered
    output = render('<spacer id="gap" aria-hidden="true" size-sm="10" size-lg="20"></spacer>')
    tables = Nokogiri::HTML.fragment(output).css('table')

    assert_equal 1, output.scan('id="gap"').size
    assert_equal 'gap', tables.first['id']
    assert_equal(%w[true true], tables.map { |table| table['aria-hidden'] })
  end

  def test_size_applies_where_no_other_size_does
    { 'size="30" size-sm="10"' => %w[10 30], 'size="30" size-lg="50"' => %w[30 50], 'size="30" size-sm="10" size-lg="50"' => %w[10 50] }.each do |sizes, heights|
      output = render("<spacer #{sizes}></spacer>")

      assert_equal heights, Nokogiri::HTML.fragment(output).css('td').map { |cell| cell['height'] }, sizes
      assert_equal heights.last(1), word_view(output).css('td').map { |cell| cell['height'] }, sizes
    end
  end

  def test_sizing_attributes_do_not_leak
    table = Nokogiri::HTML.fragment(render('<spacer size="10" size-sm="4"></spacer>')).at_css('table')

    %w[size size-sm size-lg].each { |name| assert_nil table[name] }
  end

  private

  # What Outlook Word parses: `[if !mso]` sections dropped, `[if mso]` ones revealed.
  def word_view(html)
    Nokogiri::HTML.fragment(html.gsub(/<!--\[if !mso\]><!-->.*?<!--<!\[endif\]-->/m, '').gsub(/<!--\[if mso\]>|<!\[endif\]-->/, ''))
  end
end

class HLineTest < ActiveMailTest
  def test_basic_h_line
    assert_renders(
      '<h-line></h-line>',
      '<table style="width:100%;" role="presentation" border="0" cellpadding="0" cellspacing="0"><tbody><tr><td class="h-line">&nbsp;</td></tr></tbody></table>'
    )
  end

  def test_copies_classes
    output = render('<h-line class="dashed"></h-line>')

    assert_includes output, 'dashed h-line'
  end

  def test_passes_through_attributes
    table = Nokogiri::HTML.fragment(render('<h-line id="rule" data-x="1"></h-line>')).at_css('table')

    assert_equal 'rule', table['id']
    assert_equal '1', table['data-x']
  end
end

class WrapperTest < ActiveMailTest
  def test_passes_through_attributes
    table = Nokogiri::HTML.fragment(render('<wrapper id="w" aria-label="Wrap"></wrapper>')).at_css('table')

    assert_equal 'w', table['id']
    assert_equal 'Wrap', table['aria-label']
  end

  def test_basic_wrapper
    assert_renders(
      '<wrapper class="header"></wrapper>',
      '<table class="header wrapper" style="width:100%;" role="presentation" border="0" cellpadding="0" cellspacing="0" align="center"><tbody><tr><td class="wrapper-inner"></td></tr></tbody></table>'
    )
  end
end

class BlockGridTest < ActiveMailTest
  def test_basic_block_grid
    assert_renders(
      '<block-grid up="4"></block-grid>',
      '<table class="block-grid up-4" style="width:100%;" role="presentation" border="0" cellpadding="0" cellspacing="0"><tbody><tr><td></td></tr></tbody></table>'
    )
  end

  def test_encloses_columns_but_not_authored_cells
    assert_includes render('<block-grid up="2"><columns>a</columns><columns>b</columns></block-grid>'), '<tbody><tr><td><!--[if mso]><table'
    assert_includes render('<block-grid up="2"><td>a</td><td>b</td></block-grid>'), '<tbody><tr><td>a</td><td>b</td></tr></tbody>'
  end

  def test_copies_classes
    output = render('<block-grid up="4" class="show-for-large"></block-grid>')

    assert_includes output, 'show-for-large'
  end

  def test_passes_through_attributes_without_leaking_up
    table = Nokogiri::HTML.fragment(render('<block-grid up="3" id="grid" aria-label="Grid"></block-grid>')).at_css('table')

    assert_equal 'grid', table['id']
    assert_equal 'Grid', table['aria-label']
    assert_nil table['up']
  end

  def test_non_numeric_up_is_dropped
    output = render('<block-grid up="abc"></block-grid>')

    assert_includes output, 'class="block-grid"'
    refute_includes output, 'up-abc'
  end
end

class CenterTest < ActiveMailTest
  def test_centers_itself_and_its_direct_children
    assert_renders(
      '<center><div><p></p></div></center>',
      '<center class="float-center" align="center"><div align="center" class="float-center"><p></p></div></center>'
    )
  end

  def test_keeps_its_own_attributes_and_the_children_classes
    output = render('<center id="mid" class="x"><p class="lead">kept</p></center>')

    assert_includes output, '<center class="x float-center" id="mid" align="center">'
    assert_includes output, '<p class="lead float-center" align="center">kept</p>'
  end

  def test_centers_a_transformed_child_component
    output = render('<center><cta href="#">Go</cta></center>')

    assert_includes output, '<table class="cta float-center" role="presentation" border="0" cellpadding="0" cellspacing="0" align="center">'
  end

  def test_an_author_align_does_not_duplicate_the_attribute
    output = render('<center align="left">a</center>')

    assert_equal 1, output.scan('align=').size
    assert_includes output, 'align="center"'
  end

  def test_centers_nested_menu_items
    output = render('<center><menu><item href="#"></item></menu></center>')

    assert_includes output, 'menu-item float-center'
  end
end
