# frozen_string_literal: true

require 'test_helper'

class GridTest < ActiveMailTest
  RESET = 'role="presentation" border="0" cellpadding="0" cellspacing="0"'

  def test_row_renders_a_presentation_table
    assert_renders(
      '<row></row>',
      %(<table class="row" style="width:100%;" #{RESET}><tbody><tr><td></td></tr></tbody></table>)
    )
  end

  def test_column_is_an_inline_block_box_inside_an_outlook_ghost_cell
    assert_equal(
      %(<!--[if mso]><table #{RESET} width="600"><tr><![endif]-->) +
        '<!--[if mso]><td width="600" valign="top"><![endif]-->' \
        '<div class="column small-12" style="display:inline-block;width:100%;max-width:600px;vertical-align:top;">' \
        "<table #{RESET} width=\"100%\"><tbody><tr><td valign=\"top\" class=\"edge-left edge-right columns\">One</td></tr></tbody></table></div>" \
        '<!--[if mso]></td><![endif]-->' \
        '<!--[if mso]></tr></table><![endif]-->',
      render('<columns>One</columns>')
    )
  end

  def test_widths_follow_large
    assert_equal [400, 200], widths('<row><columns large="8">A</columns><columns large="4">B</columns></row>')
  end

  def test_outlook_and_the_other_clients_get_the_same_widths
    output = render('<row><columns large="8">A</columns><columns large="4">B</columns></row>')

    assert_equal ghost_widths(output), output.scan(/max-width:(\d+)px/).flatten.map(&:to_i)
  end

  def test_outlook_gets_a_table_as_wide_as_its_columns
    { '<columns large="6">A</columns>' => 300, '<columns large="4">A</columns><columns large="4">B</columns>' => 400 }.each do |columns, width|
      assert_includes render("<row>#{columns}</row>"), %(<!--[if mso]><table #{RESET} width="#{width}"><tr><![endif]-->)
    end
  end

  def test_unsized_columns_share_the_whole_line
    assert_equal [120] * 5, widths("<row>#{'<columns>x</columns>' * 5}</row>")
  end

  def test_unsized_columns_split_what_the_sized_ones_leave
    assert_equal [400, 200], widths('<row><columns large="8">A</columns><columns>B</columns></row>')
    assert_equal [300, 150, 150], widths('<row><columns large="6">A</columns><columns>B</columns><columns>C</columns></row>')
  end

  def test_an_unsized_column_after_a_full_line_fills_the_next_one
    assert_equal [600, 600], widths('<row><columns large="12">A</columns><columns>B</columns></row>')
  end

  def test_rounding_never_overflows_the_line
    assert_operator widths("<row>#{'<columns>x</columns>' * 7}</row>").sum, :<=, 600
  end

  def test_large_is_borrowed_from_small
    assert_equal [200, 400], widths('<row><columns small="4">A</columns><columns small="8">B</columns></row>')
  end

  def test_invalid_sizes_fall_back_to_a_full_width_column
    ['large="abc"', 'large="-3"', 'large="14"', 'small="abc"', 'small="0"'].each do |attribute|
      output = render("<columns #{attribute}>x</columns>")

      assert_equal [600], ghost_widths(output), attribute
      assert_includes output, 'class="column small-12"', attribute
    end
  end

  def test_sizes_are_matched_case_insensitively
    output = render('<columns SMALL="6" Large="4">x</columns>')

    assert_equal [200], ghost_widths(output)
    assert_includes output, 'class="column small-6"'
  end

  def test_columns_that_overflow_the_line_open_a_new_outlook_table
    output = render("<row>#{'<columns large="6">x</columns>' * 4}</row>")

    assert_equal [600, 600], output.scan(/cellspacing="0" width="(\d+)"><tr><!\[endif\]/).flatten.map(&:to_i)
    assert_equal(%w[edge-left edge-right edge-left edge-right], cells(output).map { |cell| cell['class'][/edge-\w+/] })
  end

  def test_content_between_columns_is_kept_out_of_the_outlook_table
    output = render('<row><columns>One</columns><p>between</p><columns>Two</columns></row>')

    assert_equal [600, 600], ghost_widths(output)
    assert_includes output, '</tr></table><![endif]--><p>between</p><!--[if mso]><table'
  end

  def test_blanks_between_columns_never_reach_the_client
    output = render("<row>\n  <columns large=\"6\">A</columns>\n  <!-- note -->\n  <columns large=\"6\">B</columns>\n</row>")

    assert_includes output, '</div><!--[if mso]></td><![endif]--><!-- note --><!--[if mso]><td'
    assert_equal [300, 300], ghost_widths(output)
  end

  def test_a_raw_block_between_columns_keeps_them_on_one_line
    output = render("<row>\n<columns large=\"6\">A</columns>\n<raw>{% if b %}</raw>\n<columns large=\"6\">B</columns>\n<raw>{% endif %}</raw>\n</row>")

    assert_equal [300, 300], ghost_widths(output)
    assert_equal 1, output.scan('</tr></table>').size
    assert_includes output, '</div><!--[if mso]></td><![endif]-->{% if b %}<!--[if mso]><td'
    # The table closes whether or not the condition holds.
    assert_match(%r{\{% endif %\}\s*<!--\[if mso\]></tr></table>}, output)
  end

  def test_dropping_a_conditional_column_never_unbalances_the_outlook_tables
    column = ->(large, text) { "<columns large=\"#{large}\">#{text}</columns>" }
    conditional = ->(content) { "<raw>{% if a %}</raw>#{content}<raw>{% endif %}</raw>" }
    [
      "<row>#{conditional[column[12, 'A']]}#{column[12, 'B']}</row>",
      "<row>#{column[12, 'A']}#{conditional[column[12, 'B']]}</row>",
      "<row>#{column[12, 'A']}#{conditional[column[12, 'B']]}#{column[12, 'C']}</row>",
      "<container>#{conditional[column[6, 'A']]}#{column[6, 'B']}</container>"
    ].each do |source|
      output = render(source)

      [output, output.gsub(/\{% if a %\}.*?\{% endif %\}/m, '')].each do |html|
        assert_equal html.scan('<table').size, html.scan('</table>').size, source
      end
    end
  end

  def test_the_outlook_table_stays_within_one_the_author_wrote
    opening = '<!--[if mso]><table><tr><td><![endif]-->'
    closing = '<!--[if mso]></td></tr></table><![endif]-->'
    next_cell = '<!--[if mso]></td><td><![endif]-->'
    [[opening, closing], ["<raw>#{opening}</raw>", "<raw>#{closing}</raw>"], ["#{opening}#{next_cell}", "#{next_cell}#{closing}"]].each do |before, after|
      output = render("<container>#{before}<columns>A</columns>#{after}</container>")

      assert_includes output, "#{before.gsub(%r{</?raw>}, '')}<!--[if mso]><table"
      assert_includes output, "</tr></table><![endif]-->#{after.gsub(%r{</?raw>}, '')}"
    end
  end

  def test_a_condition_around_an_outlook_table_of_the_author_keeps_ours_inside_it
    opening = '<!--[if mso]><table><tr><td><![endif]-->'
    closing = '<!--[if mso]></td></tr></table><![endif]-->'
    [
      ["<raw>{% if a %}</raw>#{opening}", "#{closing}<raw>{% endif %}</raw>"],
      ["<raw>{% if a %}</raw><raw>#{opening}</raw>", "<raw>#{closing}</raw><raw>{% endif %}</raw>"],
      ["<raw>{% if a %}#{opening}</raw>", "<raw>#{closing}{% endif %}</raw>"]
    ].each do |before, after|
      output = render("<row>#{before}<columns>A</columns>#{after}</row>")

      assert_includes output, "{% if a %}#{opening}<!--[if mso]><table", before
      assert_includes output, "</tr></table><![endif]-->#{closing}{% endif %}", after
    end
  end

  def test_content_for_outlook_beside_a_column_stays_out_of_its_table
    note = '<!--[if mso]><table width="300"><tr><td>a</td></tr></table><![endif]-->'

    [note, "\n#{note}\n", "<!-- b -->#{note}<!-- b -->", "<raw>#{note}</raw>", "\n<raw>\n#{note}\n</raw>\n", "<raw><!-- b -->#{note}#{note}</raw>"].each do |written|
      output = render("<row>#{written}<columns>A</columns>#{written}</row>")

      before, after = output.split(%r{<!--\[if mso\]><table [^>]*width="600"[^>]*><tr><!\[endif\]-->.*<!--\[if mso\]></tr></table><!\[endif\]-->}m)

      assert_equal [written.scan(note).size] * 2, [before, after].map { |side| side.scan(note).size }, written
    end
  end

  def test_a_loop_around_a_column_sizes_each_cell_and_not_their_table
    [["\n<raw>{% for %}</raw>\n", "\n<raw>{% endfor %}</raw>\n"], ["<raw>\n<!-- c -->{% for %}\n</raw>", "<raw>\n{% endfor %}\n</raw>"]].each do |before, after|
      output = render("<row>#{before}<columns large=\"6\">A</columns>#{after}</row>")

      refute_match(/<!--\[if mso\]><table[^>]* width=/, output, before)
      assert_equal [300], ghost_widths(output), before
      assert_match(/\{% for %\}<!--\[if mso\]><td /, output, before)
      assert_match(%r{</td><!\[endif\]-->\{% endfor %\}\s*<!--\[if mso\]></tr>}, output, before)
    end
  end

  def test_a_value_printed_beside_a_column_keeps_its_distance_from_the_text
    [' <raw>{{ name }}</raw> ', '<raw> {{ name }} </raw>'].each do |name|
      output = render("<container><b>Hello</b>#{name}<columns>A</columns>#{name}<b>Bye</b></container>")

      assert_match(%r{</b>\s+\{\{ name \}\}}, output, name)
      assert_match(/\{\{ name \}\}\s+<b>/, output, name)
    end
  end

  def test_a_loop_beside_a_column_sizes_each_cell_and_not_their_table
    output = render('<row><columns large="4">A</columns><raw>{% for %}</raw><columns large="4">B</columns><raw>{% endfor %}</raw></row>')

    refute_match(/<!--\[if mso\]><table[^>]* width=/, output)
    assert_equal [200, 200], ghost_widths(output)
  end

  def test_a_loop_around_an_outlook_table_of_the_author_keeps_the_width_of_ours
    output = render('<row><raw>{% for %}<!--[if mso]><table><tr><td><![endif]--></raw><columns large="6">A</columns>' \
                    '<raw><!--[if mso]></td></tr></table><![endif]-->{% endfor %}</raw></row>')

    assert_match(/<!--\[if mso\]><table[^>]* width="300"/, output)
  end

  def test_an_image_or_a_shape_for_outlook_does_not_part_a_condition_from_its_table
    ['<img src="a.png">', '<br>', '<hr>', '<v:rect fill="true" />', '<v:rect><v:fill src="a.png" /></v:rect>'].each do |content|
      output = render("<row><raw>{% if a %}</raw><!--[if mso]>#{content}<![endif]--><columns>A</columns><raw>{% endif %}</raw></row>")

      assert_includes output, '<tr><![endif]-->{% if a %}', content
      assert_match(%r{\{% endif %\}<!--\[if mso\]></tr></table>}, output, content)
    end
  end

  def test_an_authored_conditional_around_a_column_stays_inside_the_outlook_table
    output = render('<row><!--[if !mso]><!--><columns large="6">A</columns><!--<![endif]--><columns large="6">B</columns></row>')

    assert_match(/<tr><!\[endif\]--><!--\[if !mso\]><!-->/, output)
    assert_equal [300, 300], ghost_widths(output)
    assert_equal 1, output.scan('</tr></table>').size
  end

  def test_a_condition_on_other_content_stays_out_of_the_outlook_table
    output = render('<row><columns>A</columns><raw>{% if b %}</raw><p>b</p><raw>{% endif %}</raw></row>')

    assert_includes output, '</tr></table><![endif]-->{% if b %}<p>b</p>{% endif %}'
  end

  def test_unsized_columns_split_what_is_left_of_their_own_line
    assert_equal [350, 350, 250], widths('<row><columns large="7">A</columns><columns large="7">B</columns><columns>C</columns></row>')
    assert_equal [400, 400, 200], widths('<row><columns large="8">A</columns><columns large="8">B</columns><columns>C</columns></row>')
  end

  def test_a_row_does_not_wrap_authored_cells_in_another_cell
    assert_includes render('<row><td>a</td><td>b</td></row>'), '<tbody><tr><td>a</td><td>b</td></tr></tbody>'
  end

  def test_content_beside_an_authored_cell_gets_its_own_cell
    [
      ['<td>a</td> <columns large="6">b</columns>', %w[a b]],
      ['<columns large="4">a</columns><th>b</th><columns large="4">c</columns><p>d</p>', %w[a b cd]],
      ['<raw>{% if a %}</raw><td>a</td><raw>{% endif %}</raw><columns large="6">b</columns>', %w[a b]]
    ].each do |content, texts|
      output = render("<row>#{content}</row>").gsub(/<!--\[if mso\]>.*?<!\[endif\]-->/, '')
      line = Nokogiri::HTML.fragment(output).at_css('.row > tbody > tr')

      assert_equal(texts, line.elements.map(&:text), content)
      assert_empty line.elements.map(&:name) - %w[td th], content
    end
  end

  def test_a_condition_on_an_authored_cell_stays_out_of_the_next_one
    output = render('<row><raw>{% if a %}</raw><td>a</td><raw>{% endif %}</raw><!-- b --><columns>b</columns></row>')

    assert_includes output, '<tr>{% if a %}<td>a</td>{% endif %}<td><!-- b --><!--[if mso]>'
  end

  def test_a_comment_between_two_authored_cells_gets_no_cell
    assert_includes render('<row><td>a</td><!-- c --><td>b</td></row>'), '<tr><td>a</td><!-- c --><td>b</td></tr>'
  end

  def test_a_condition_on_an_authored_cell_keeps_the_comments_it_holds
    output = render('<row><columns>a</columns><raw>{% if b %}</raw><!-- b --><td>b</td><raw>{% endif %}</raw></row>')

    assert_includes output, '</td>{% if b %}<!-- b --><td>b</td>{% endif %}</tr>'
  end

  def test_a_raw_block_may_print_the_cells_of_a_row
    assert_includes render('<row><raw><td>a</td></raw></row>'), '<tbody><tr><td>a</td></tr></tbody>'
  end

  def test_blanks_of_a_raw_block_do_not_part_two_columns
    column = '<columns large="6">x</columns>'
    output = render("<row>#{column}<raw>\n  {% endif %}\n  {% if b and c %}\n</raw>#{column}</row>")

    assert_includes output, '<![endif]-->{% endif %}{% if b and c %}<!--[if mso]>'
    assert_includes render("<p>a</p><raw>\n{{ b }}\n</raw><p>c</p>"), "</p>\n{{ b }}\n<p>"
  end

  def test_blanks_before_any_template_tag_do_not_part_two_columns
    column = '<columns large="6">x</columns>'
    ['{% else %}', '{{#if b}}', '{{^b}}', '{{/if}}', '{{else}}', '{{ else }}', '{{else if b}}', '{{~#if b}}', '{{~else~}}', '{{! b }}', '<!-- b -->'].each do |tag|
      output = render("<row>#{column}<raw>{{/a}}\n  #{tag}</raw>#{column}</row>")

      assert_includes output, "<![endif]-->{{/a}}#{tag}<!--[if mso]>"
    end
    # It prints something: the blank before it may matter.
    ['{{a}} {{elsewhere}}', '{{a}} <b>{{b}}</b>', '<i>a</i> <b>b</b>'].each do |text|
      assert_includes render("<row>#{column}<raw>#{text}</raw>#{column}</row>"), text
    end
  end

  def test_columns_registered_under_another_tag_are_laid_out
    core = ActiveMail::Core.new(components: { 'cols' => ActiveMail::Components::Columns })
    output = core.transpile('<row><cols large="6"><row><columns large="6">in</columns></row></cols><columns large="6">B</columns></row>')

    assert_equal [300, 138, 300], ghost_widths(output)
  end

  def test_columns_narrower_than_their_gutters_never_get_a_negative_width
    output = render('<row><columns large="1"><row><columns>in</columns></row></columns></row>', container_width: 200)

    assert_equal [16, 0], ghost_widths(output)
  end

  def test_a_lone_column_renders_without_a_row
    output = render('<container><columns>x</columns></container>')

    assert_includes output, %(<tr><td><!--[if mso]><table #{RESET} width="600"><tr><![endif]--><!--[if mso]><td width="600")
  end

  def test_column_count_and_container_width_options
    assert_equal [200], widths('<columns large="2">x</columns>', column_count: 6)
    assert_equal [400], widths('<columns large="6">x</columns>', container_width: 800)
  end

  def test_nested_columns_fit_in_the_gutters_of_their_parent
    assert_equal [300, 138, 138], widths(<<~INKY)
      <row><columns large="6"><row><columns large="6">in</columns><columns large="6">in</columns></row></columns><columns large="6"></columns></row>
    INKY
      .first(3)
  end

  def test_nested_columns_of_a_middle_parent
    assert_includes widths(<<~INKY), 184
      <row><columns large="4">a</columns><columns large="4"><row><columns>in</columns></row></columns><columns large="4">c</columns></row>
    INKY
  end

  def test_nested_columns_of_a_collapsed_row_use_the_whole_parent
    assert_equal [300, 150], widths('<row class="collapse"><columns large="6"><row><columns large="6">in</columns></row></columns></row>')
  end

  def test_columns_of_a_collapsed_row_have_no_gutter
    assert_equal(['flush-left flush-right columns'] * 2, cells(render(halves.sub('<row', '<row class="collapse"'))).map { |cell| cell['class'] })
  end

  def test_a_row_nested_in_a_collapsed_row_has_no_gutter
    output = render("<row class=\"collapse\"><columns>#{halves}</columns></row>")

    assert_equal(['flush-left flush-right columns'] * 3, cells(output).map { |cell| cell['class'] })
  end

  def test_a_column_hidden_on_desktop_takes_no_gutter_there
    output = render("<row>#{%w[hide-for-large first last].map { |name| %(<columns large="6" class="#{name}">x</columns>) }.join}</row>")
    classes = cells(output).drop(1).map { |cell| cell['class'] }

    assert_equal ['first edge-left small-edge-left small-edge-right columns', 'last edge-right small-edge-left small-edge-right columns'], classes
  end

  def test_a_wide_column_hidden_on_desktop_keeps_the_lines_of_the_others
    %w[auto 6 12].each do |large|
      hidden = %(<columns class="hide-for-large"#{%( large="#{large}") unless large == 'auto'}>x</columns>)
      a, _, b = cells(render("<row><columns>a</columns>#{hidden}<columns>b</columns></row>")).map { |cell| cell['class'].split.grep(/\Aedge/) }

      assert_equal large == '12' ? [%w[edge-left edge-right]] * 2 : [%w[edge-left], %w[edge-right]], [a, b], large
    end
  end

  def test_text_between_two_columns_ends_their_line
    output = render('<row><columns large="6">a</columns>or<columns large="6">b</columns></row>')

    assert_equal(['edge-left edge-right columns'] * 2, cells(output).map { |cell| cell['class'] })
    assert_match(%r{</table><!\[endif\]-->or<!--\[if mso\]><table}, output)
  end

  def test_a_panel_around_the_container_does_not_narrow_the_grid
    halved = ->(before, after) { widths("#{before}<container>#{halves}</container>#{after}") }

    assert_equal [300, 300], halved['<callout>', '</callout>']
    assert_equal [300, 300], halved['<info-box>', '</info-box>']
    assert_equal [284, 284], halved['<container><callout>', '</callout></container>']
    assert_equal [600, 268, 268], halved['<container><row><columns><callout>', '</callout></columns></row></container>']
  end

  def test_a_panel_without_a_container_narrows_the_grid
    assert_equal [284, 284], widths("<callout>#{halves}</callout>")
  end

  def test_a_panel_around_a_component_derived_from_container_does_not_narrow_the_grid
    core = ActiveMail::Core.new(components: { 'page' => Class.new(ActiveMail::Components::Container) })

    assert_equal [300, 300], ghost_widths(core.transpile("<callout><page>#{halves}</page></callout>"))
  end

  def test_the_grid_leaves_room_for_the_padding_of_a_derived_container
    padded = Class.new(ActiveMail::Components::Container) { define_method(:horizontal_inset) { Rational(40) } }
    core = ActiveMail::Core.new(components: { 'page' => padded })

    assert_equal [280, 280], ghost_widths(core.transpile("<page>#{halves}</page>"))
    assert_equal [280, 280], ghost_widths(core.transpile("<callout><page>#{halves}</page></callout>"))
  end

  def test_a_row_replaced_by_the_host_still_collapses
    replacement = Class.new(ActiveMail::Components::Base) { define_method(:transform) { |_node, inner| "<section>#{inner}</section>" } }
    output = ActiveMail::Core.new(components: { 'row' => replacement }).transpile(halves.sub('<row', '<row class="collapse"'))

    assert_equal(['flush-left flush-right columns'] * 2, cells(output).map { |cell| cell['class'] })
  end

  def test_a_component_derived_from_row_collapses_too
    core = ActiveMail::Core.new(components: { 'band' => Class.new(ActiveMail::Components::Row) })
    output = core.transpile(halves.gsub('<row', '<band').gsub('</row', '</band').sub('<band', '<band class="collapse"'))

    assert_equal(['flush-left flush-right columns'] * 2, cells(output).map { |cell| cell['class'] })
  end

  def test_nested_columns_leave_room_for_the_padding_of_a_derived_column
    padded = Class.new(ActiveMail::Components::Columns) { define_method(:horizontal_inset) { Rational(100) } }
    output = ActiveMail::Core.new(components: { 'columns' => padded }).transpile("<row><columns>#{halves}</columns></row>")

    # 600 - 2 × 16 of gutters - 100 of padding.
    assert_equal [600, 234, 234], ghost_widths(output)
  end

  def test_nested_widths_follow_the_gutter_tokens
    ActiveMail.tokens.spacing :container_gutter, '30px'
    ActiveMail.tokens.spacing :sm, '10px'

    # 300 - 30 of edge - 10 of gutter, halved.
    assert_equal [300, 130, 130, 300],
                 widths("<row><columns large=\"6\">#{halves}</columns><columns large=\"6\">x</columns></row>")
  end

  def test_nested_columns_leave_room_for_the_padding_of_a_panel
    # 600 - 2 × 16 of gutters, then 2 × 16 of padding, plus the 5px border of the info box.
    assert_equal [600, 268, 268], widths("<row><columns><callout>#{halves}</callout></columns></row>")
    assert_equal [600, 265, 265], widths("<row><columns><info-box>#{halves}</info-box></columns></row>")
  end

  def test_the_room_left_by_a_panel_follows_its_padding_token
    ActiveMail.tokens.spacing :md, '24px'

    # 600 - 2 × 16 of gutters, then 2 × 24 of padding, plus the 5px border of the info box.
    assert_equal [600, 260, 260], widths("<row><columns><callout>#{halves}</callout></columns></row>")
    assert_equal [600, 257, 257], widths("<row><columns><info-box>#{halves}</info-box></columns></row>")
  end

  def test_edges_and_mobile_gutters_are_named_by_classes
    output = render("<row>#{'<columns large="4">x</columns>' * 3}</row>")

    assert_equal(['edge-left small-edge-left small-edge-right columns', 'small-edge-left small-edge-right columns',
                  'edge-right small-edge-left small-edge-right columns'], cells(output).map { |cell| cell['class'] })
  end

  def test_columns_kept_side_by_side_on_mobile_keep_their_gutters
    output = render("<row>#{'<columns small="4" large="4">x</columns>' * 3}</row>")

    assert_equal(['edge-left columns', 'columns', 'edge-right columns'], cells(output).map { |cell| cell['class'] })
    assert_equal 3, output.scan('class="column small-4"').size
  end

  def test_columns_paired_on_mobile_get_the_gutters_of_their_mobile_line
    output = render("<row>#{'<columns small="6" large="3">x</columns>' * 4}</row>")

    assert_equal(['edge-left small-edge-left small-gutter-right columns', 'small-gutter-left small-edge-right columns',
                  'small-edge-left small-gutter-right columns', 'edge-right small-gutter-left small-edge-right columns'],
                 cells(output).map { |cell| cell['class'] })
  end

  def test_columns_stacked_on_desktop_only_get_inner_gutters_on_mobile
    output = render('<row><columns small="6" large="12">a</columns><columns small="6" large="12">b</columns></row>')

    assert_equal(['edge-left edge-right small-edge-left small-gutter-right columns', 'edge-left edge-right small-gutter-left small-edge-right columns'],
                 cells(output).map { |cell| cell['class'] })
  end

  def test_nested_edges_are_flush
    nested = cells(render("<row><columns>#{halves}</columns></row>")).select { |cell| cell['class'].include?('flush') }

    assert_equal(['flush-left small-flush-left small-flush-right columns', 'flush-right small-flush-left small-flush-right columns'], nested.map { |cell| cell['class'] })
  end

  def test_valign_reaches_the_outlook_cell_and_the_box
    output = render('<columns valign="middle">x</columns>')

    assert_includes output, '<td width="600" valign="middle">'
    assert_includes output, 'vertical-align:middle;'
  end

  def test_valign_reads_the_values_browsers_accept
    { 'center' => 'middle', 'MIDDLE' => 'middle', ' Bottom ' => 'bottom', 'baseline' => 'top' }.each do |authored, applied|
      output = render("<columns valign=\"#{authored}\">x</columns>")

      assert_includes output, %(<td width="600" valign="#{applied}">), authored
      assert_includes output, "vertical-align:#{applied};", authored
    end
  end

  def test_unknown_valign_falls_back_to_top
    assert_includes render('<columns valign="&quot;>oops">x</columns>'), '<td width="600" valign="top"><![endif]-->'
  end

  def test_author_attributes_land_on_the_content_cell
    cell = cells(render('<columns id="col" class="quote" style="background:#fff" title="a &quot;b&quot;" align="center">x</columns>')).first

    assert_equal(['col', 'background:#fff;', 'a "b"', 'center'], %w[id style title align].map { |name| cell[name] })
    assert_includes cell['class'].split, 'quote'
    assert_nil cell['width']
  end

  def test_grid_attributes_stay_out_of_the_markup
    cell = cells(render('<columns small="6" large="6" width="50">x</columns>')).first

    assert_empty(%w[small large width].select { |name| cell.key?(name) })
  end

  def test_visibility_classes_apply_to_the_whole_box
    hidden = Nokogiri::HTML.fragment(render('<columns class="hide-for-large note">x</columns>'))
    shown = render('<columns class="show-for-large note">x</columns>')

    assert_equal 'column small-12 hide-for-large', hidden.at_css('.column')['class']
    assert_equal 'note edge-left edge-right columns', hidden.at_css('.columns')['class']
    assert_includes shown, 'class="column small-12 column-for-large"'
    assert_includes shown, 'class="note edge-left edge-right columns"'
    # An inline display would beat the class that hides the box.
    refute_includes shown, 'display:inline-block'
  end

  def test_a_replaced_columns_component_receives_the_authored_node
    output = ActiveMail::Core.new(components: { 'columns' => CustomComponent }).transpile('<row><columns large="6">x</columns></row>')

    assert_includes output, '<td><div class="custom">x</div></td>'
  end

  private

  def halves
    '<row><columns large="6">A</columns><columns large="6">B</columns></row>'
  end

  def cells(output)
    Nokogiri::HTML.fragment(output).css('td.columns')
  end

  def ghost_widths(output)
    output.scan(/<!--\[if mso\]><td width="(\d+)"/).flatten.map(&:to_i)
  end

  def widths(input, **)
    ghost_widths(render(input, **))
  end
end
