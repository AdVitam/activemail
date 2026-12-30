# frozen_string_literal: true

require_relative 'quality_test_helper'
require 'mail'
require 'action_mailer'

class GuardTest < QualityTest
  CLEAN_DOC = <<~HTML.freeze
    <!DOCTYPE html>
    <html lang="en">
      <head><meta charset="utf-8"><title>Welcome</title></head>
      <body>
        <table role="presentation"><tr><td>#{'padding ' * 200}</td></tr></table>
        <img src="logo.png" alt="Logo" width="120">
      </body>
    </html>
  HTML

  def setup
    super
    @guard = ActiveMail::Quality::Guard.new
  end

  def test_rejects_non_positive_thresholds
    assert_raises(ArgumentError) { ActiveMail::Quality::Guard.new(max_bytes: 0) }
    assert_raises(ArgumentError) { ActiveMail::Quality::Guard.new(min_full_doc_bytes: -1) }
    assert_raises(ArgumentError) { ActiveMail::Quality::Guard.new(max_style_chars: 0) }
  end

  def test_rejects_unknown_disable_rule
    assert_raises(ArgumentError) { ActiveMail::Quality::Guard.new(disable: [:nope]) }
  end

  def test_blank_lang_attribute_is_a_violation
    html = %(<html lang="   "><head></head><body>#{'x ' * 600}</body></html>)

    assert_includes rules(html), :lang
  end

  def rules(html)
    @guard.violations(html).map(&:rule)
  end

  def test_clean_document_has_no_violations
    assert_empty @guard.violations(CLEAN_DOC)
    assert @guard.valid?(CLEAN_DOC)
  end

  def test_oversized_html_violates_max_bytes
    guard = ActiveMail::Quality::Guard.new(max_bytes: 100)
    violations = guard.violations(CLEAN_DOC)

    assert_includes violations.map(&:rule), :max_bytes
    refute guard.valid?(CLEAN_DOC)
  end

  def test_under_max_bytes_does_not_violate
    refute_includes rules(CLEAN_DOC), :max_bytes
  end

  def test_table_without_presentation_role_violates
    html = CLEAN_DOC.sub('role="presentation"', '')

    assert_includes rules(html), :table_role
  end

  def test_table_role_check_can_be_disabled
    guard = ActiveMail::Quality::Guard.new(disable: [:table_role])
    html = CLEAN_DOC.sub('role="presentation"', '')

    refute_includes guard.violations(html).map(&:rule), :table_role
  end

  def test_img_without_alt_violates
    html = CLEAN_DOC.sub('alt="Logo"', '')

    assert_includes rules(html), :img_alt
  end

  def test_empty_alt_is_allowed
    html = CLEAN_DOC.sub('alt="Logo"', 'alt=""')

    refute_includes rules(html), :img_alt
  end

  def test_img_alt_check_can_be_disabled
    guard = ActiveMail::Quality::Guard.new(disable: [:img_alt])
    html = CLEAN_DOC.sub('alt="Logo"', '')

    refute_includes guard.violations(html).map(&:rule), :img_alt
  end

  def test_full_doc_missing_lang_violates
    html = CLEAN_DOC.sub('<html lang="en">', '<html>')

    assert_includes rules(html), :lang
  end

  def test_empty_lang_violates
    html = CLEAN_DOC.sub('lang="en"', 'lang=""')

    assert_includes rules(html), :lang
  end

  def test_lang_check_can_be_disabled
    guard = ActiveMail::Quality::Guard.new(disable: [:lang])
    html = CLEAN_DOC.sub('<html lang="en">', '<html>')

    refute_includes guard.violations(html).map(&:rule), :lang
  end

  def test_malformed_html_violates_parse_error
    html = %(<html lang="en"><head></head><body><b><i>oops</b></i>#{'x ' * 600}</body></html>)

    assert_includes rules(html), :parse_error
  end

  def test_unknown_html5_tag_is_not_a_parse_error
    html = %(<html lang="en"><head></head><body><section>#{'x ' * 600}</section></body></html>)

    refute_includes rules(html), :parse_error
  end

  def test_parse_error_check_can_be_disabled
    guard = ActiveMail::Quality::Guard.new(disable: [:parse_error])
    html = '<html lang="en"><body><b><i>oops</b></i></body></html>'

    refute_includes guard.violations(html).map(&:rule), :parse_error
  end

  def test_tiny_full_doc_violates_min_bytes
    html = '<html lang="en"><body>hi</body></html>'

    assert_includes rules(html), :min_full_doc_bytes
  end

  def test_fragment_is_not_subject_to_full_doc_rules
    # No <html>: lang and min_full_doc_bytes must not fire even when tiny.
    fragment = '<table role="presentation"><tr><td>hi</td></tr></table>'
    violations = rules(fragment)

    refute_includes violations, :lang
    refute_includes violations, :min_full_doc_bytes
  end

  def test_fragment_still_checks_table_and_img
    fragment = '<table><tr><td><img src="x.png"></td></tr></table>'
    violations = rules(fragment)

    assert_includes violations, :table_role
    assert_includes violations, :img_alt
  end

  def test_violation_carries_rule_and_message
    violation = @guard.violations('<html lang="en"><body>hi</body></html>').find { |v| v.rule == :lang } ||
                @guard.violations('<table><tr><td>x</td></tr></table>').first

    assert_kind_of Symbol, violation.rule
    assert_kind_of String, violation.message
    refute_empty violation.message
  end

  def test_translation_missing_text_violates
    html = CLEAN_DOC.sub('padding', 'translation missing: en.hello')

    assert_includes rules(html), :translation_missing
  end

  def test_translation_missing_class_violates
    html = CLEAN_DOC.sub('<img', '<span class="translation_missing" title="x">Hello</span><img')

    assert_includes rules(html), :translation_missing
  end

  def test_clean_document_has_no_translation_missing
    refute_includes rules(CLEAN_DOC), :translation_missing
  end

  def test_two_html_roots_violate_single_root
    html = "#{CLEAN_DOC}<html lang=\"en\"><body>again</body></html>"

    assert_includes rules(html), :single_root
  end

  def test_two_body_roots_violate_single_root
    html = CLEAN_DOC.sub('</body>', '<body>nested</body></body>')

    assert_includes rules(html), :single_root
  end

  def test_single_root_passes_on_clean_document
    refute_includes rules(CLEAN_DOC), :single_root
  end

  def test_message_rules_are_skipped_for_a_plain_html_string
    refute_includes rules(CLEAN_DOC), :text_part_present
  end

  def test_multipart_message_with_plain_text_has_no_violations
    assert_empty @guard.violations(build_mail(text: 'Hello there'))
  end

  def test_message_without_text_part_violates_text_part_present
    assert_includes message_rules(build_mail(text: nil)), :text_part_present
  end

  def test_blank_text_part_violates_text_part_present
    assert_includes message_rules(build_mail(text: '  ')), :text_part_present
  end

  def test_text_part_with_markup_violates_text_part_plain
    assert_includes message_rules(build_mail(text: 'Hi <br> there')), :text_part_plain
  end

  def test_plain_text_with_angle_brackets_is_not_markup
    refute_includes message_rules(build_mail(text: 'if a < b and c > d')), :text_part_plain
  end

  def test_translation_missing_in_subject_or_text_violates
    assert_includes message_rules(build_mail(text: 'translation missing: en.x')), :translation_missing_text
    assert_includes message_rules(build_mail(text: 'ok', subject: 'translation missing: en.s')), :translation_missing_text
  end

  def test_message_without_html_violates_html_part_present_and_still_gets_message_rules
    mail = Mail.new do
      content_type 'text/plain; charset=UTF-8'
      body 'only text'
    end
    found = message_rules(mail)

    assert_includes found, :html_part_present
    assert_includes found, :text_part_present
  end

  def test_blank_or_missing_title_is_a_violation
    assert_includes rules(CLEAN_DOC.sub('<title>Welcome</title>', '')), :title
    assert_includes rules(CLEAN_DOC.sub('Welcome', '  ')), :title
    refute_includes rules(CLEAN_DOC), :title
  end

  def test_title_is_not_required_of_a_fragment
    refute_includes rules('<table role="presentation"><tr><td>hi</td></tr></table>'), :title
  end

  def test_anchor_without_href_is_a_violation
    assert_includes rules(CLEAN_DOC.sub('<img', '<a>no link</a><img')), :anchor_href
    assert_includes rules(CLEAN_DOC.sub('<img', '<a href=" ">blank</a><img')), :anchor_href
    refute_includes rules(CLEAN_DOC.sub('<img', '<a href="https://example.com">ok</a><img')), :anchor_href
  end

  def test_unresolved_placeholder_is_a_violation
    assert_includes rules(CLEAN_DOC.sub('<img', '{{ first_name }}<img')), :placeholder
    refute_includes rules(CLEAN_DOC.sub('<img', '<style>a{b:{c}}</style><img')), :placeholder
    refute_includes rules(CLEAN_DOC), :placeholder
  end

  def test_placeholder_pattern_is_public
    assert_match ActiveMail::Quality::BuiltinRules::PLACEHOLDER, 'Hello {{name}}'
    refute_match ActiveMail::Quality::BuiltinRules::PLACEHOLDER, 'Hello {name}'
  end

  def test_placeholder_ignores_style_and_script_blocks
    html = CLEAN_DOC.sub('<img', '<script>var a = {{b}};</script><img')

    refute_includes rules(html), :placeholder
  end

  def test_unsupported_color_in_inline_style_is_a_violation
    ['color:rgb(0 0 0 / 50%)', 'color:rgba(0,0,0,50%)', 'color:hsl(10 20% 30%)', 'color:color-mix(in srgb, red, blue)', 'color:var(--brand)',
     'color:rgba(0, 0, 0, 0.5)', 'color:rgb(0 0 0 / 0.5)', 'color:rgb(0 128 0)', 'color:rgb(0, 128, 0, 0.5)', 'color:oklch(60% 0.1 200)',
     'color:lab(50% 40 59)', 'color:hwb(194 0% 0%)', 'color:#00000080', 'color:#0008',
     'color:hsla(10, 20%, 30%, 0.5)', 'color:lch(50% 40 59)', 'color:oklab(40% 0.1 0.1)', 'color:color(display-p3 1 0 0)',
     'color:light-dark(red, blue)', 'background-image:cross-fade(red, blue, 50%)'].each do |style|
      assert_includes rules(CLEAN_DOC.sub('<img', %(<p style="#{style}">x</p><img))), :unsupported_color, style
    end
  end

  def test_supported_colors_pass
    html = CLEAN_DOC.sub('<img', '<p style="color:#fff;border-color:#a1b2c3;background:rgb(1, 2, 3)">x &#8203;#1234</p><img')

    refute_includes rules(html), :unsupported_color
  end

  def test_a_syntax_gmail_cannot_parse_in_a_style_block_is_a_violation
    colors = ['rgb(0 128 0)', 'rgb(0 0 0 / 50%)', 'rgba(0 0 0 / 0.5)', 'hsl(210 40% 98%)', 'oklch(60% 0.1 200)', 'oklab(40% 0.1 0.1)',
              'lab(50% 40 59)', 'lch(50% 40 59)', 'hwb(194 0% 0%)', 'color(display-p3 1 0 0)', 'color-mix(in srgb, red, blue)',
              'cross-fade(red, blue, 50%)']
    selectors = [':is(.a, .b)', ':where(.a)', 'p:not(.a, .b)', 'p:not(:nth-child(2), .b)', 'p:not(:lang(fr, en))', '[class~="a" i]']
    blocks = colors.map { |color| ".a { color: #{color}; }" } + selectors.map { |selector| "#{selector} { color: red; }" } +
             ['@media (width >= 500px) { .a { color: red; } }', '@media screen and (400px<width<700px) { .a { color: red; } }',
              '.a { color: red !IMPORTANT; }', '.a { color: red! iMportant }']

    blocks.each { |css| assert_equal [:gmail_syntax], rules(with_styles(css)), css }
  end

  # Every notation is valid CSS: https://github.com/hteumeuleu/email-bugs/issues/167
  def test_the_unicode_ranges_gmail_cannot_parse_are_violations
    { %w[u+a640-a69f u+1f?? u+?? U+?? U+0-FF,u+??] => [:gmail_syntax],
      %w[U+0-FF U+A640-A69F U+a640-a69f U+1F?? U+0?? u+0a640-0a69f u+0-ff] => [] }.each do |ranges, violations|
      ranges.each do |range|
        css = "@font-face { font-family: X; unicode-range: #{range}; src: url(https://example.com/x.woff2) } u+a { color: red; }"

        assert_equal violations, rules(with_styles(css)), range
      end
    end
  end

  def test_a_syntax_gmail_cannot_parse_is_still_a_violation_after_inlining
    ['p:not(.a, .b):hover { color: red; }', '@media (max-width: 500px) { p:not(.a, .b) { color: red; } }',
     '@media (max-width: 500px) { p:not(.a, .b):hover, .c { color: red; } }', '@media (max-width: 500px) { :is(.a, .b) { color: red; } }',
     '@media (max-width: 500px) { p:not([class="a"], [href^="b"]) { color: red; } }',
     '@media (max-width: 500px) { p:not(.a, :nth-child(2)) { color: red; } }', '@media (max-width: 500px)) { .a { color: red; } }',
     '@media(max-width: 500px){[href$=".pdf"i]{color:red}}'].each do |css|
      assert_includes rules(ActiveMail::Inliner::Premailer.new.inline(with_styles(css))), :gmail_syntax, css
    end
  end

  def test_unbalanced_braces_in_a_style_block_are_a_violation
    ['.a { color: red', '.a { color: red } }', '@media (max-width: 500px) { .a { color: red }', '.a { content: "}"; '].each do |css|
      assert_equal [:gmail_syntax], rules(with_styles(css)), css
    end
  end

  def test_a_syntax_gmail_parses_passes
    ['.a { color: red ! important; margin: 0!important }', '.a { color: rgb( 0 , 128 , 0 ); background: rgba(0, 0, 0, 0.5); border-color: hsl(210, 40%, 98%); }',
     '.a:not(.b), .c, [class~="d"] { color: red; }', '.a:not(:nth-child(2)), .b { color: rgb(1, 2, 3); }', '@media only screen and (min-width: 500px) { .a > .b { color: red; } }',
     '/* oklch(60% 0.1 200) :is(.a) */ .my-color { color: red; }', '.a::after { content: ":)"; } .b:nth-child(2) { color: red; }',
     '.a::before { content: "\\""; } .b::before { content: ")"; }', ".a { content: '{'; } /* don't { */ .b { content: '\\''; }",
     '.a::before { content: "/*"; } .b { color: red; } .c::before { content: "*/ :is(.a) oklch(1 2 3)"; }', 'p:not([title="a, b"]) { color: red; }',
     '[class="s"], [title="a)"] { background: url("a.png"); content: ")"; }'].each do |css|
      assert_empty rules(with_styles(css)), css
    end
  end

  def test_unsupported_color_outside_a_style_attribute_passes
    html = with_styles('.a { color: rgba(0, 0, 0, 0.5); }').sub('<img', '<p>rgba(0, 0, 0, 0.5)</p><img')

    refute_includes rules(html), :unsupported_color
  end

  def test_data_table_with_its_own_scoped_headers_needs_no_role
    table = '<table><thead><tr><th scope="col">A</th></tr></thead><tbody><tr><td>1</td></tr></tbody></table>'

    refute_includes rules(table), :table_role
    refute_includes rules(table.gsub(%r{</?t(?:head|body)>}, '')), :table_role
    assert_includes rules(table.sub(' scope="col"', '')), :table_role
  end

  def test_scoped_headers_of_a_nested_table_do_not_exempt_the_outer_one
    nested = '<table><tr><td><table><tr><th scope="row">A</th></tr></table></td></tr></table>'

    assert_equal ['1 <table> missing role="presentation" (layout) or th[scope] (data)'], messages(nested, :table_role)
  end

  def test_layout_table_nested_in_a_data_table_still_needs_its_role
    nested = '<table><tr><th scope="row"><table><tr><td>A</td></tr></table></th></tr></table>'

    assert_equal 1, messages(nested, :table_role).size
  end

  def test_img_without_a_width_in_pixels_violates
    ['', 'width=""', 'width="100%"', 'width="auto"', 'width="120px"'].each do |width|
      html = CLEAN_DOC.sub('width="120"', width)

      assert_match(/\A1 <img> .*logo\.png\z/, messages(html, :img_width).first, width)
    end
  end

  def test_img_with_a_width_in_pixels_passes
    refute_includes rules(CLEAN_DOC), :img_width
  end

  def test_style_blocks_are_measured_together
    half = 'a' * (16_384 / 2)

    refute_includes rules(with_styles(half, half)), :head_style_size
    assert_includes rules(with_styles(half, half, 'a')), :head_style_size
  end

  def test_style_size_threshold_is_configurable_and_counts_characters
    guard = ActiveMail::Quality::Guard.new(max_style_chars: 4)

    assert guard.valid?(with_styles('éééé'))
    assert_equal [:head_style_size], guard.violations(with_styles('ééééé')).map(&:rule)
  end

  def test_adjacent_braces_in_any_style_block_violate
    html = with_styles('a { b: c }', '@media print{a{b:c}}')

    assert_equal [:adjacent_braces], rules(html)
    assert_match(/\A1 <style>/, messages(html, :adjacent_braces).first)
  end

  def test_separated_braces_and_placeholders_are_not_adjacent_braces
    refute_includes rules(with_styles("@media print { a { b: c } }\n@media print {a{b:c}\n}")), :adjacent_braces
    refute_includes rules(CLEAN_DOC.sub('<img', '{{name}}<img')), :adjacent_braces
  end

  def test_html_entities_in_the_text_part_are_a_violation
    assert_includes message_rules(build_mail(text: 'Tom &amp; Jerry')), :text_entities
    assert_includes message_rules(build_mail(text: 'caf&#233; &#xE9; &nbsp;')), :text_entities
    refute_includes message_rules(build_mail(text: 'Tom & Jerry; a < b')), :text_entities
  end

  def test_new_rules_can_be_disabled
    guard = ActiveMail::Quality::Guard.new(disable: %i[title anchor_href placeholder unsupported_color text_entities])
    html = CLEAN_DOC.sub('<title>Welcome</title>', '').sub('<img', '<a>x</a>{{y}}<p style="color:var(--a)">z</p><img')

    assert_empty guard.violations(build_mail(html: html, text: '&amp;'))
  end

  def test_declined_send_is_a_violation_unless_allowed
    assert_equal [:declined], @guard.violations(ActionMailer::Base::NullMail.new).map(&:rule)
    assert_empty @guard.violations(ActionMailer::Base::NullMail.new, allow_declined: true)
    refute @guard.valid?(ActionMailer::Base::NullMail.new)
    assert @guard.valid?(ActionMailer::Base::NullMail.new, allow_declined: true)
  end

  def test_skip_exempts_a_built_in_rule_and_keeps_the_others
    html = '<html><body><img src="x.png"></body></html>'
    all = @guard.violations(html).map(&:rule)

    assert_includes all, :img_alt
    assert_includes all, :lang
    assert_equal all - [:img_alt], @guard.violations(html, skip: %i[img_alt]).map(&:rule)
    refute @guard.valid?(html, skip: %i[img_alt])
  end

  def test_skip_exempts_a_custom_rule_and_a_message_rule
    custom = ActiveMail::Quality::Rule.html(:no_x) { |_doc, html| 'has x' if html.include?('padding') }
    guard = ActiveMail::Quality::Guard.new(rules: [custom])
    mail = build_mail(html: CLEAN_DOC, text: nil)

    assert_includes guard.violations(CLEAN_DOC).map(&:rule), :no_x
    assert guard.valid?(CLEAN_DOC, skip: %i[no_x])
    assert_includes guard.violations(mail).map(&:rule), :text_part_present
    assert guard.valid?(mail, skip: %i[text_part_present no_x])
  end

  def test_skip_rejects_unknown_rule_names
    error = assert_raises(ArgumentError) { @guard.violations(CLEAN_DOC, skip: %i[img_alt nope]) }

    assert_includes error.message, ':nope'
  end

  def test_skip_accepts_a_disabled_rule
    guard = ActiveMail::Quality::Guard.new(disable: %i[img_alt])

    assert guard.valid?(CLEAN_DOC, skip: %i[img_alt])
  end

  def test_skip_is_validated_for_a_declined_send_too
    assert_raises(ArgumentError) { @guard.violations(ActionMailer::Base::NullMail.new, skip: %i[nope]) }
  end

  def test_html_part_present_can_be_disabled
    guard = ActiveMail::Quality::Guard.new(disable: %i[html_part_present text_part_present])
    mail = Mail.new do
      content_type 'text/plain; charset=UTF-8'
      body 'only text'
    end

    assert_empty guard.violations(mail)
  end

  def test_violation_to_s_formats_rule_and_message
    violation = ActiveMail::Quality::Guard::Violation.new(rule: :img_alt, message: 'bad')

    assert_equal '[img_alt] bad', violation.to_s
  end

  def test_message_html_rules_run_on_the_html_part
    assert_includes message_rules(build_mail(text: 'ok', html: CLEAN_DOC.sub('alt="Logo"', ''))), :img_alt
  end

  def test_message_rules_can_be_disabled
    guard = ActiveMail::Quality::Guard.new(disable: %i[text_part_present text_part_plain])

    assert_empty guard.violations(build_mail(text: nil))
  end

  def test_custom_html_rule
    rule = ActiveMail::Quality::Rule.html(:no_justify) do |_doc, html|
      'justified text' if html.include?('justify')
    end
    guard = ActiveMail::Quality::Guard.new(rules: [rule])
    violations = guard.violations(CLEAN_DOC.sub('padding', 'text-align: justify'))

    assert_equal [:no_justify], violations.map(&:rule)
    assert_equal 'justified text', violations.first.message
    assert_empty guard.violations(CLEAN_DOC)
  end

  def test_custom_html_rule_receives_the_parsed_document
    rule = ActiveMail::Quality::Rule.html(:one_logo) { |doc, _html| 'no logo' unless doc.at_css('img[src="logo.png"]') }
    guard = ActiveMail::Quality::Guard.new(rules: [rule])

    assert_empty guard.violations(CLEAN_DOC)
    assert_equal [:one_logo], guard.violations(CLEAN_DOC.sub('logo.png', 'other.png')).map(&:rule)
  end

  def test_custom_rule_can_report_several_messages
    rule = ActiveMail::Quality::Rule.html(:many) { |_doc, _html| %w[a b] }
    violations = ActiveMail::Quality::Guard.new(rules: [rule]).violations(CLEAN_DOC)

    assert_equal %w[a b], violations.map(&:message)
  end

  def test_custom_message_rule_receives_the_mail
    rule = ActiveMail::Quality::Rule.message(:subject_set) { |mail| 'missing subject' if mail.subject.to_s.empty? }
    guard = ActiveMail::Quality::Guard.new(rules: [rule])

    assert_includes guard.violations(build_mail(text: 'ok', subject: '')).map(&:rule), :subject_set
    assert_empty guard.violations(build_mail(text: 'ok', subject: 'Hello'))
  end

  def test_rejects_a_custom_rule_reusing_a_builtin_name
    rule = ActiveMail::Quality::Rule.html(:img_alt) { |_doc, _html| nil }

    assert_raises(ArgumentError) { ActiveMail::Quality::Guard.new(rules: [rule]) }
  end

  def test_rejects_unknown_rule_level
    assert_raises(ArgumentError) { ActiveMail::Quality::Rule.new(:x, :other, proc {}) }
  end

  def test_html_is_parsed_once_per_check
    parses = 0
    counting = Nokogiri.method(:HTML)
    rule = ActiveMail::Quality::Rule.html(:noop) { |_doc, _html| nil }
    guard = ActiveMail::Quality::Guard.new(rules: [rule])

    Nokogiri.stub(:HTML, lambda { |*args|
      parses += 1
      counting.call(*args)
    }) { guard.violations(CLEAN_DOC) }

    assert_equal 1, parses
  end

  private

  def with_styles(*blocks)
    CLEAN_DOC.sub('</head>') { "#{blocks.map { |css| "<style>#{css}</style>" }.join}</head>" }
  end

  def messages(html, rule)
    @guard.violations(html).select { |violation| violation.rule == rule }.map(&:message)
  end

  def message_rules(mail)
    @guard.violations(mail).map(&:rule)
  end

  def build_mail(html: CLEAN_DOC, **) = super
end
