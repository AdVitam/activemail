# frozen_string_literal: true

require 'test_helper'

class TokensTest < ActiveMailTest
  def test_ships_neutral_defaults
    tokens = ActiveMail::Tokens.new

    refute_empty tokens.color(:primary).to_s
    refute_empty tokens.color(:text).to_s
    refute_empty tokens.color(:background).to_s
    refute_empty tokens.font(:body).to_s
    refute_empty tokens.spacing(:md).to_s
  end

  def test_outlook_font_is_a_stack_word_can_resolve
    assert_equal 'Arial, sans-serif', ActiveMail::Tokens.new.font!(:outlook)
  end

  def test_setter_overrides_value
    tokens = ActiveMail::Tokens.new
    tokens.color(:primary, '#123456')

    assert_equal '#123456', tokens.color(:primary)
  end

  def test_rejects_blank_values
    tokens = ActiveMail::Tokens.new

    assert_raises(ArgumentError) { tokens.color(:primary, '') }
    assert_raises(ArgumentError) { tokens.color(:primary, '   ') }
  end

  def test_strict_readers_raise_on_unknown_key
    tokens = ActiveMail::Tokens.new
    primary = tokens.color(:primary)

    assert_equal primary, tokens.color!(:primary)
    assert_raises(KeyError) { tokens.color!(:does_not_exist) }
    assert_raises(KeyError) { tokens.font!(:does_not_exist) }
    assert_raises(KeyError) { tokens.spacing!(:does_not_exist) }
  end

  def test_setter_accepts_string_name
    tokens = ActiveMail::Tokens.new
    tokens.spacing('md', '20px')

    assert_equal '20px', tokens.spacing(:md)
  end

  def test_getter_returns_nil_for_unknown
    assert_nil ActiveMail::Tokens.new.color(:does_not_exist)
  end

  def test_to_h_returns_frozen_snapshot
    tokens = ActiveMail::Tokens.new

    assert_predicate tokens.to_h, :frozen?
    assert_predicate tokens.to_h[:color], :frozen?
    assert_raises(FrozenError) { tokens.to_h[:color][:primary] = '#000' }
    # The internal store is untouched by mutating the returned snapshot.
    refute_nil tokens.color(:primary)
  end

  def test_to_scss_emits_prefixed_vars
    scss = ActiveMail::Tokens.new.to_scss

    assert_includes scss, '$am-color-primary:'
    assert_includes scss, '$am-font-body:'
    assert_includes scss, '$am-spacing-md:'
    assert_includes scss, '$am-spacing-container-gutter: 16px !default;'
    assert_includes scss, '!default;'
  end

  def test_to_scss_reflects_overrides
    tokens = ActiveMail::Tokens.new
    tokens.color(:primary, '#abcdef')

    assert_includes tokens.to_scss, '$am-color-primary: #abcdef !default;'
  end

  def test_to_scss_underscores_become_dashes
    assert_includes ActiveMail::Tokens.new.to_scss, '$am-color-button-text:'
  end

  def test_radius_group_ships_defaults_and_overrides
    tokens = ActiveMail::Tokens.new

    refute_empty tokens.radius(:button).to_s
    tokens.radius(:button, '6px')

    assert_equal '6px', tokens.radius(:button)
    assert_equal '6px', tokens.radius!(:button)
    assert_raises(KeyError) { tokens.radius!(:does_not_exist) }
  end

  def test_to_scss_emits_radius_vars
    assert_includes ActiveMail::Tokens.new.to_scss, '$am-radius-button:'
    assert_includes ActiveMail::Tokens.new.to_scss, '$am-radius-box:'
  end

  def test_load_bulk_configures_grouped_tokens
    tokens = ActiveMail::Tokens.new
    tokens.load(color: { primary: '#111111', secondary_text: '#222222' }, radius: { button: '6px' })

    assert_equal '#111111', tokens.color(:primary)
    assert_equal '#222222', tokens.color(:secondary_text)
    assert_equal '6px', tokens.radius(:button)
  end

  def test_load_rejects_unknown_group
    assert_raises(KeyError) { ActiveMail::Tokens.new.load(nope: { a: 'b' }) }
  end

  def test_button_style_defaults_to_filled_variant
    style = ActiveMail::Tokens.new.button_style(:primary)

    assert_equal '#2a9d8f', style.background
    assert_equal '#ffffff', style.color
    assert_equal '4px', style.radius
    assert_equal '12px 24px', style.padding
    assert_nil style.border
  end

  def test_button_style_secondary_falls_back_to_button_text_without_outline
    style = ActiveMail::Tokens.new.button_style(:secondary)

    assert_equal '#264653', style.background
    assert_equal '#ffffff', style.color
    assert_nil style.border
  end

  def test_button_style_outline_is_token_driven
    tokens = ActiveMail::Tokens.new
    tokens.load(color: { secondary: '#ffffff', secondary_text: '#0f4447', secondary_border: 'rgba(15, 68, 71, 0.6)' })
    style = tokens.button_style(:secondary)

    assert_equal '#ffffff', style.background
    assert_equal '#0f4447', style.color
    assert_equal 'rgba(15, 68, 71, 0.6)', style.border
  end

  def test_a_length_without_a_unit_is_refused_and_names_its_token
    [%i[spacing md], %i[spacing button_x], %i[radius button], %i[radius box]].each do |group, name|
      ['12', '-12', '.5', '1.50', ' 12 ', '24 px', '4px 8 px', '50 %', '12 24px', '12px 24', '8 8 0 0', '0 8', '8px/4', '8 calc(1px * 2)'].each do |value|
        tokens = ActiveMail::Tokens.new
        setters = [-> { tokens.public_send(group, name, value) }, -> { tokens.load(group => { name => value }) }]

        setters.each do |setter|
          assert_equal "#{group} token #{name} needs a unit right after its number, got #{value.inspect}", assert_raises(ArgumentError, &setter).message
        end
        assert_equal ActiveMail::Tokens.new.to_h, tokens.to_h
      end
    end
  end

  def test_a_button_length_may_be_zero_or_in_any_unit
    ['0', '0.0', '12px', '.5em', '50%', '4px 8px', '0 4px', '0 0 8px 8px', '8px / 0', 'calc(1px + 2px)', 'calc(8px * 2 + 1px)', 'calc(2 * (1px + 2px)) 4px'].each do |value|
      tokens = ActiveMail::Tokens.new
      tokens.load(spacing: { button_y: value, button_x: '10px' }, radius: { button: value })
      style = tokens.button_style(:primary)

      assert_equal ["#{value} 10px", value], [style.padding, style.radius]
    end
  end

  def test_a_spacing_the_grid_cannot_compute_names_its_token
    tokens = ActiveMail::Tokens.new
    tokens.spacing(:sm, '1em')

    error = assert_raises(ArgumentError) { tokens.spacing_px(:sm) }

    assert_equal 'spacing token sm must be in px and not negative, got "1em"', error.message
  end

  def test_only_a_positive_pixel_length_sizes_the_grid
    tokens = ActiveMail::Tokens.new

    ['-8px', '1e1px', '1_0px', '1px/2px', "8px\n"].each do |value|
      tokens.spacing(:sm, value)

      assert_raises(ArgumentError, value) { tokens.spacing_px(:sm) }
    end
    { '0' => 0, '0px' => 0, '8.5px' => 8.5, '16px' => 16 }.each do |value, pixels|
      tokens.spacing(:sm, value)

      assert_equal pixels, tokens.spacing_px(:sm)
    end
  end

  def test_derived_colors_fall_back_until_configured
    tokens = ActiveMail::Tokens.new

    assert_equal tokens.color(:button_text), tokens.color(:secondary_text)
    assert_equal tokens.color(:background), tokens.color!(:info_box_background)
    assert_nil tokens.color(:secondary_border)
    tokens.color(:secondary_text, '#0f4447')

    assert_equal '#0f4447', tokens.color(:secondary_text)
  end

  def test_scss_bridge_emits_derived_colors_and_null_for_unset_ones
    scss = ActiveMail::Tokens.new.to_scss

    assert_includes scss, '$am-color-secondary-text: #ffffff !default;'
    assert_includes scss, '$am-color-secondary-border: null !default;'
  end
end
