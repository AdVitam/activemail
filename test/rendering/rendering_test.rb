# frozen_string_literal: true

require 'test_helper'
require 'support/scss_compiler'
require_relative 'browser'

# The markup tests cannot see a wrapped line or a column that stops short of the screen edge: these measure them.
class RenderingTest < ActiveMailTest
  DESKTOP = 1000
  MOBILE = 375
  CONTAINER = 600
  GUTTER = 16
  PANEL_PADDING = 16
  INFO_BOX_BORDER = 5
  # Column widths are floored to a whole pixel.
  ROUNDING = 1

  IMAGE = ['<svg xmlns="http://www.w3.org/2000/svg" width="568" height="284"/>'].pack('m0').freeze

  SAMPLES = {
    halves: '<row><columns large="6" id="a">a</columns><columns large="6" id="b">b</columns></row>',
    thirds: '<row><columns large="4" id="a">a</columns><columns large="4" id="b">b</columns><columns large="4" id="c">c</columns></row>',
    remainder: '<row><columns large="8" id="a">a</columns><columns id="b">b</columns></row>',
    five: "<row>#{%w[a b c d e].map { |id| %(<columns id="#{id}">#{id}</columns>) }.join("\n")}</row>",
    small_thirds: "<row>#{%w[a b c].map { |id| %(<columns small="4" large="4" id="#{id}">#{id}</columns>) }.join}</row>",
    small_quote: '<row><columns small="1" large="2" id="a"></columns><columns small="10" large="8" id="b">b</columns>' \
                 '<columns small="1" large="2" id="c"></columns></row>',
    beside_cell: '<row><td id="a">a</td><columns large="6" id="b">b</columns></row>',
    block_grid: '<block-grid up="2"><columns id="a">a</columns><columns id="b">b</columns></block-grid>',
    raw_blanks: "<row><columns large=\"6\" id=\"a\">a</columns><raw>\n<!-- c -->\n</raw><columns large=\"6\" id=\"b\">b</columns></row>",
    loop: "<row>\n<raw>{% for %}</raw>\n<columns large=\"6\" id=\"a\">a</columns>\n<raw>{% endfor %}</raw>\n</row>",
    padded: "<row>#{%w[a b].map { |id| %(<columns large="6" style="padding:40px"><p id="#{id}">#{id}</p></columns>) }.join}</row>",
    padded_pairs: "<row>#{%w[a b c d].map { |id| %(<columns small="6" large="3" style="padding:0 24px"><p id="#{id}">#{id}</p></columns>) }.join}</row>",
    collapse: '<row class="collapse"><columns large="6" id="a">a</columns><columns large="6" id="b">b</columns></row>',
    middle: '<row><columns large="6" valign="middle" id="a"><spacer size="100"></spacer></columns>' \
            '<columns large="6" valign="middle" id="b">b</columns></row>',
    top: '<row><columns large="6" id="a"><spacer size="100"></spacer></columns><columns large="6" id="b">b</columns></row>',
    tall: "<row>#{%w[none top middle bottom].map do |valign|
      %(<columns large="3" #{%(valign="#{valign}") unless valign == 'none'} style="height:200px"><span id="#{valign}">x</span></columns>)
    end.join}</row>",
    visibility: '<row><columns large="6" class="show-for-large" id="a">a</columns>' \
                '<columns large="6" class="hide-for-large" id="b">b</columns><columns large="6" id="c">c</columns></row>',
    visible_row: '<row class="show-for-large"><columns large="6" id="a">a</columns><columns large="6" id="b">b</columns></row>',
    visible_columns: '<row><columns large="6" class="show-for-large" id="a">a</columns>' \
                     '<columns large="6" class="show-for-large" id="b">b</columns></row>',
    swapped_rows: '<row class="show-for-large"><columns id="a">a</columns></row><row class="hide-for-large"><columns id="b">b</columns></row>',
    pairs: "<row>#{%w[a b c d].map { |id| %(<columns small="6" large="3"><p id="#{id}">#{id}</p></columns>) }.join}</row>",
    visible_text: '<row><columns><p class="show-for-large" id="a">a</p><p id="b">b</p></columns></row>',
    pair_around_hidden: '<row><columns small="6" large="4"><p id="a">a</p></columns><columns large="4" class="show-for-large"><p id="b">b</p></columns>' \
                        '<columns small="6" large="4"><p id="c">c</p></columns></row>',
    visible_panel: '<row><columns id="outer"><info-box class="show-for-large"><row><columns large="6" id="a">a</columns>' \
                   '<columns large="6" id="b">b</columns></row></info-box></columns></row>',
    callout: '<row><columns id="outer"><callout><row><columns large="6" id="a">a</columns>' \
             '<columns large="6" id="b">b</columns></row></callout></columns></row>',
    bare_callout: '<callout><row><columns large="6" id="a">a</columns><columns large="6" id="b">b</columns></row></callout>',
    panel_around_container: '<callout><container><row><columns large="6" id="a">a</columns>' \
                            '<columns large="6" id="b">b</columns></row></container></callout>',
    panel_between_containers: '<container><callout><container><row><columns large="6" id="a">a</columns>' \
                              '<columns large="6" id="b">b</columns></row></container></callout></container>',
    hidden_first: "<row><columns large=\"6\" class=\"hide-for-large\">m</columns>#{%w[a b].map do |id|
      %(<columns large="6"><p id="#{id}">#{id}</p></columns>)
    end.join}</row>",
    info_box: '<row><columns id="outer"><info-box><row><columns large="6" id="a">a</columns>' \
              '<columns large="6" id="b">b</columns></row></info-box></columns></row>',
    spacer: '<row><columns id="a"><spacer size-sm="10" size-lg="40"></spacer></columns></row>',
    button: '<row><columns><button class="expand" href="https://example.com" id="a">Go</button></columns></row>',
    button_label: '<row><columns><button class="expand" href="https://example.com"><span id="a">Go</span></button></columns></row>',
    centered: '<row><columns class="text-center"><span id="a">a</span></columns></row>',
    mobile_text: '<row><columns><p class="hide-for-large" id="a">a</p><callout class="hide-for-large" id="b">b</callout>' \
                 '<div class="hide-for-large" id="c">c</div></columns></row>',
    visible_cells: '<row><columns><table width="100%"><tr><td class="show-for-large" id="a">a</td><td class="show-for-large" id="b">b</td></tr>' \
                   '</table></columns></row>',
    visible_lines: '<row><columns><table width="100%" cellspacing="0"><tr class="show-for-large"><th class="show-for-large" id="a">a</th>' \
                   '<th class="show-for-large" id="b">b</th></tr><tr class="hide-for-large"><td id="c">c</td>' \
                   '<th class="hide-for-large" id="d">d</th></tr></table></columns></row>',
    image: "<row><columns><img src=\"data:image/svg+xml;base64,#{IMAGE}\" width=\"568\" height=\"284\" alt=\"\" id=\"a\"></columns></row>",
    image_by_height: "<row><columns><img src=\"data:image/svg+xml;base64,#{IMAGE}\" height=\"100\" alt=\"\" id=\"a\"></columns></row>",
    # Its first column is widened after delivery.
    oversized: '<row><columns large="6" id="a">a</columns><columns large="6" id="b">b</columns></row>'
  }.freeze

  STYLE_BLOCK = %r{(?<=<style>).*?(?=</style>)}m

  # `.a.b` becomes `.x_a.b` in the styles while the markup gets `x_a x_b`.
  # https://www.caniemail.com/features/css-selector-chaining/
  PREFIX_CLASSES = lambda do |html|
    prefixed = html.gsub(STYLE_BLOCK) { |css| css.gsub(/(?<![\w.-])((?:[a-z][\w-]*)?)\.(?=[a-z])/i, '\1.x_') }
    prefixed.gsub(/(?<= class=")[^"]*/) { |names| names.split.map { |name| "x_#{name}" }.join(' ') }
  end

  # What each family of clients leaves of the delivered email.
  CLIENTS = {
    full: ->(html) { html },
    # LaPoste, SFR, Gmail with a third-party account.
    without_style: ->(html) { html.gsub(%r{<style\b.*?</style>}m, '') },
    # Orange. https://www.caniemail.com/features/css-important/
    orange: ->(html) { html.gsub(/(?:box-sizing|border-radius)\s*:[^;"}]*;?/, '').gsub(' role="presentation"', '').gsub(' !important', '') },
    outlook_com: PREFIX_CLASSES
  }.freeze

  WITH_MEDIA_QUERIES = %i[full outlook_com].freeze
  # Their desktop rules are lost, or lose to the inline styles.
  WITHOUT_DESKTOP_RULES = (CLIENTS.keys - WITH_MEDIA_QUERIES).freeze

  # Available width of each sample, in the grid that holds the ids listed.
  DESKTOP_LINES = {
    halves: [CONTAINER, %w[a b]],
    thirds: [CONTAINER, %w[a b c]],
    remainder: [CONTAINER, %w[a b]],
    five: [CONTAINER, %w[a b c d e]],
    small_thirds: [CONTAINER, %w[a b c]],
    small_quote: [CONTAINER, %w[a b c]],
    block_grid: [CONTAINER, %w[a b]],
    raw_blanks: [CONTAINER, %w[a b]],
    loop: [CONTAINER, %w[a b]],
    collapse: [CONTAINER, %w[a b]],
    middle: [CONTAINER, %w[a b]],
    callout: [CONTAINER - (2 * GUTTER) - (2 * PANEL_PADDING), %w[a b]],
    bare_callout: [CONTAINER - (2 * PANEL_PADDING), %w[a b]],
    panel_around_container: [CONTAINER, %w[a b]],
    panel_between_containers: [CONTAINER - (2 * PANEL_PADDING), %w[a b]],
    info_box: [CONTAINER - (2 * GUTTER) - (2 * PANEL_PADDING) - INFO_BOX_BORDER, %w[a b]]
  }.freeze

  class << self
    # A failure is kept too: every test would wait for Chrome again.
    def pages
      raise @failure if @failure

      @pages ||= Browser.measure(documents)
    rescue StandardError => e
      @failure = e
      raise
    end

    private

    def documents
      css = ScssCompiler.compile
      SAMPLES.each_key.with_object({}) do |sample, documents|
        html = deliver(sample, css)
        CLIENTS.keys.product([DESKTOP, MOBILE]) do |client, width|
          documents["#{sample}-#{client}-#{width}"] = [width, CLIENTS.fetch(client).call(html)]
        end
      end
    end

    def deliver(sample, css)
      body = SAMPLES.fetch(sample)
      body = "<container>#{body}</container>" unless body.include?('<container>')
      template = "<!DOCTYPE html><html><head><style>#{css}</style></head><body>#{body}</body></html>"
      html = ActiveMail::Inliner::Premailer.new.inline(ActiveMail::Core.new.transpile(template))
      return html.sub(/max-width:\s*300px/, 'max-width:310px') if sample == :oversized

      # What the template engine of the host does.
      html.sub(/\{% for %\}(.*)\{% endfor %\}/m) { |loop| loop + loop.sub('id="a"', 'id="b"') }.gsub(/\{% \w+ %\}/, '')
    end
  end

  def setup
    super
    return if Browser.executable

    message = 'no Chrome in PATH: install one or set CHROME_BIN'
    ENV['CI'] ? flunk(message) : skip(message)
  end

  CLIENTS.each_key do |client|
    DESKTOP_LINES.each do |sample, (available, ids)|
      define_method("test_#{sample}_fills_one_line_on_desktop_#{client}") do
        assert_one_line(columns(sample, ids, client: client), available)
      end
    end

    SAMPLES.each_key do |sample|
      [DESKTOP, MOBILE].each do |width|
        define_method("test_#{sample}_does_not_overflow_#{width}_#{client}") do
          assert_operator page(sample, client: client, width: width).scroll_width, :<=, width
        end
      end
    end
  end

  %i[halves thirds remainder five block_grid raw_blanks loop collapse middle].each do |sample|
    define_method("test_#{sample}_stacks_at_full_width_on_mobile") do
      assert_stacked columns(sample, DESKTOP_LINES.fetch(sample).last, width: MOBILE), MOBILE
    end
  end

  { callout: 2 * PANEL_PADDING, info_box: (2 * PANEL_PADDING) + INFO_BOX_BORDER }.each do |sample, inset|
    define_method("test_#{sample}_grid_stacks_at_full_width_on_mobile") do
      assert_stacked columns(sample, %w[a b], width: MOBILE), MOBILE - (2 * GUTTER) - inset
    end
  end

  def test_small_columns_stay_side_by_side_on_mobile
    assert_one_line columns(:small_thirds, %w[a b c], width: MOBILE), MOBILE
    assert_one_line columns(:small_quote, %w[a b c], width: MOBILE), MOBILE
    assert_in_delta MOBILE * 10 / 12.0, columns(:small_quote, %w[b], width: MOBILE).first.width, ROUNDING
  end

  def test_columns_paired_on_mobile_line_up
    a, b, c, d = %w[a b c d].map { |id| element(:pairs, id, width: MOBILE).cell }

    assert_operator c.top, :>, a.top
    assert_in_delta GUTTER, a.left, ROUNDING
    assert_in_delta a.left, c.left, ROUNDING
    assert_in_delta MOBILE - GUTTER, b.right, ROUNDING
    assert_in_delta b.right, d.right, ROUNDING
  end

  def test_stacked_columns_with_a_padding_line_up_on_mobile
    %w[a b].map { |id| element(:padded, id, width: MOBILE).cell }.each do |cell|
      assert_in_delta GUTTER, cell.left, ROUNDING
      assert_in_delta MOBILE - GUTTER, cell.right, ROUNDING
    end
  end

  def test_paired_columns_with_a_padding_line_up_on_mobile
    a, b, c, d = %w[a b c d].map { |id| element(:padded_pairs, id, width: MOBILE).cell }

    [a, c].each { |cell| assert_in_delta GUTTER, cell.left, ROUNDING }
    [b, d].each { |cell| assert_in_delta MOBILE - GUTTER, cell.right, ROUNDING }
    assert_in_delta b.left - a.right, d.left - c.right, ROUNDING
  end

  def test_a_column_hidden_on_phones_takes_no_gutter
    a, c = %w[a c].map { |id| element(:pair_around_hidden, id, width: MOBILE).cell }

    assert_in_delta GUTTER, a.left, ROUNDING
    assert_in_delta GUTTER, c.left - a.right, ROUNDING
    assert_in_delta MOBILE - GUTTER, c.right, ROUNDING
    assert_in_delta a.top, c.top, ROUNDING
    assert_one_line columns(:pair_around_hidden, %w[a b c]), CONTAINER
  end

  WITH_MEDIA_QUERIES.each do |client|
    define_method("test_a_column_hidden_on_desktop_takes_no_gutter_#{client}") do
      a, b = %w[a b].map { |id| element(:hidden_first, id, client: client).cell }

      assert_in_delta ((DESKTOP - CONTAINER) / 2) + GUTTER, a.left, ROUNDING
      assert_in_delta GUTTER, b.left - a.right, ROUNDING
      assert_in_delta ((DESKTOP + CONTAINER) / 2) - GUTTER, b.right, ROUNDING
      assert_in_delta a.top, b.top, ROUNDING
    end

    define_method("test_text_shown_on_desktop_is_legible_#{client}") do
      { visible_text: %w[a b], visibility: %w[a c] }.each do |sample, ids|
        shown, plain = ids.map { |id| element(sample, id, client: client).cell.height }

        assert_operator plain, :>, 10
        assert_in_delta plain, shown, ROUNDING, sample
      end
    end

    define_method("test_visibility_classes_swap_columns_at_the_breakpoint_#{client}") do
      assert_equal [true, false, true], shown(:visibility, %w[a b c], client: client)
      assert_equal [false, true, true], shown(:visibility, %w[a b c], client: client, width: MOBILE)
      assert_one_line columns(:visibility, %w[a c], client: client), CONTAINER
    end

    define_method("test_columns_shown_on_desktop_stay_side_by_side_#{client}") do
      assert_one_line columns(:visible_columns, %w[a b], client: client), CONTAINER
      assert_equal [false, false], shown(:visible_columns, %w[a b], client: client, width: MOBILE)
    end

    define_method("test_visibility_classes_swap_rows_at_the_breakpoint_#{client}") do
      assert_equal [true, false], shown(:swapped_rows, %w[a b], client: client)
      assert_equal [false, true], shown(:swapped_rows, %w[a b], client: client, width: MOBILE)
    end
  end

  def test_a_table_or_a_cell_shown_on_desktop_keeps_its_width
    assert_one_line columns(:visible_row, %w[a b]), CONTAINER
    assert_one_line columns(:visible_panel, %w[a b]), DESKTOP_LINES.fetch(:info_box).first
    %i[visible_row visible_panel].each { |sample| assert_equal [0, 0], widths(sample, %w[a b], width: MOBILE) }
  end

  WITH_MEDIA_QUERIES.each do |client|
    define_method("test_text_hidden_on_desktop_#{client}") do
      assert_equal [0, 0, 0], heights(:mobile_text, client: client)
      heights(:mobile_text, client: client, width: MOBILE).each { |height| assert_operator height, :>, 10 }
    end

    define_method("test_cells_shown_on_desktop_stay_side_by_side_#{client}") do
      a, b = %w[a b].map { |id| element(:visible_cells, id, client: client).cell }

      assert_in_delta a.top, b.top, ROUNDING
      assert_operator b.left, :>=, a.right
    end

    define_method("test_lines_of_a_table_swap_at_the_breakpoint_#{client}") do
      assert_table_line %w[a b], CONTAINER, hidden: %w[c d], client: client
      assert_table_line %w[c d], MOBILE, hidden: %w[a b], client: client, width: MOBILE
    end
  end

  WITHOUT_DESKTOP_RULES.each do |client|
    define_method("test_the_mobile_text_remains_#{client}") do
      heights(:mobile_text, client: client).each { |height| assert_operator height, :>, 10 }
    end

    define_method("test_the_mobile_line_of_a_table_remains_#{client}") do
      assert_table_line %w[c d], CONTAINER, hidden: %w[a b], client: client
    end

    define_method("test_the_mobile_alternative_remains_#{client}") do
      assert_equal [false, true, true], shown(:visibility, %w[a b c], client: client)
      assert_one_line columns(:visibility, %w[b c], client: client), CONTAINER
      assert_equal [false, true], shown(:swapped_rows, %w[a b], client: client)
      assert_in_delta 10, element(:spacer, 'a', client: client).cell.height, ROUNDING
    end
  end

  def test_valign_moves_the_shorter_column
    tall, short = columns(:middle, %w[a b])

    assert_in_delta tall.middle, short.middle, ROUNDING
    assert_operator short.top, :>, tall.top + 10

    tall, short = columns(:top, %w[a b])

    assert_in_delta tall.top, short.top, ROUNDING
  end

  CLIENTS.each_key do |client|
    define_method("test_valign_places_the_content_of_a_column_with_a_height_#{client}") do
      none, top, middle, bottom = %w[none top middle bottom].map { |id| element(:tall, id, client: client).cell }

      assert_in_delta top.top, none.top, ROUNDING
      assert_in_delta 200, bottom.top + bottom.height - top.top, 2 * ROUNDING
      assert_in_delta (top.middle + bottom.middle) / 2, middle.middle, ROUNDING
    end
  end

  def test_responsive_spacer_shows_a_single_height
    assert_in_delta 40, element(:spacer, 'a').cell.height, ROUNDING
    assert_in_delta 10, element(:spacer, 'a', width: MOBILE).cell.height, ROUNDING
  end

  def test_expand_button_fills_the_column
    CLIENTS.each_key do |client|
      assert_in_delta CONTAINER - (2 * GUTTER), element(:button, 'a', client: client).cell.width, ROUNDING, client
      assert_in_delta MOBILE - (2 * GUTTER), element(:button, 'a', client: client, width: MOBILE).cell.width, ROUNDING, client
    end
  end

  def test_centered_text_sits_in_the_middle
    %i[button_label centered].product(CLIENTS.keys, [DESKTOP, MOBILE]) do |sample, client, width|
      label = element(sample, 'a', client: client, width: width).cell

      assert_in_delta width / 2.0, label.left + (label.width / 2), ROUNDING, "#{sample} #{client} #{width}"
    end
  end

  def test_an_image_narrowed_by_the_screen_keeps_its_ratio
    CLIENTS.each_key do |client|
      [[DESKTOP, 568], [MOBILE, MOBILE - (2 * GUTTER)]].each do |width, expected|
        image = element(:image, 'a', client: client, width: width).cell

        assert_in_delta expected, image.width, ROUNDING, client
        assert_in_delta expected / 2.0, image.height, ROUNDING, client
      end
    end
  end

  def test_an_image_sized_by_its_height_alone_keeps_it
    CLIENTS.keys.product([DESKTOP, MOBILE]) do |client, width|
      image = element(:image_by_height, 'a', client: client, width: width).cell

      assert_in_delta 200, image.width, ROUNDING, client
      assert_in_delta 100, image.height, ROUNDING, client
    end
  end

  def test_a_column_stands_beside_an_authored_cell
    CLIENTS.each_key do |client|
      cell, column = %w[a b].map { |id| element(:beside_cell, id, client: client).cell }

      assert_operator cell.right, :<=, column.left + ROUNDING, client
      assert_operator cell.top, :<, column.top + column.height, client
    end
  end

  def test_the_measures_see_a_wrapped_line
    assert_raises(Minitest::Assertion) { assert_one_line columns(:oversized, %w[a b]), CONTAINER }
  end

  private

  def page(sample, client: :full, width: DESKTOP)
    self.class.pages.fetch("#{sample}-#{client}-#{width}")
  end

  def element(sample, id, **)
    page(sample, **).elements.fetch(id)
  end

  def columns(sample, ids, **)
    ids.map { |id| element(sample, id, **).column }
  end

  def shown(sample, ids, **)
    widths(sample, ids, **).map(&:positive?)
  end

  def widths(sample, ids, **)
    columns(sample, ids, **).map(&:width)
  end

  def heights(sample, **)
    %w[a b c].map { |id| element(sample, id, **).cell.height }
  end

  def assert_one_line(boxes, available)
    boxes.each_cons(2) { |left, right| assert_in_delta left.right, right.left, 0.5, "gap or wrapped line: #{boxes.map(&:to_h)}" }
    assert_in_delta available, boxes.sum(&:width), ROUNDING * boxes.size
  end

  def assert_table_line(ids, available, hidden:, **)
    first, last = ids.map { |id| element(:visible_lines, id, **).cell }

    assert_equal([0, 0], hidden.map { |id| element(:visible_lines, id, **).cell.height })
    assert_in_delta first.top, last.top, ROUNDING
    assert_in_delta available - (2 * GUTTER), last.right - first.left, ROUNDING
  end

  def assert_stacked(boxes, available)
    boxes.each { |box| assert_in_delta available, box.width, ROUNDING, boxes.map(&:to_h) }
    boxes.each_cons(2) { |upper, lower| assert_operator lower.top, :>=, upper.top + upper.height - ROUNDING, boxes.map(&:to_h) }
  end
end
