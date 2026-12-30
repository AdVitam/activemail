# typed: strict
# frozen_string_literal: true

require 'sorbet-runtime'
require_relative 'tokens/defaults'
require_relative 'tokens/button_style'
require_relative 'tokens/scss_serializer'

module ActiveMail
  class Tokens
    extend T::Sig

    sig { void }
    def initialize
      @stores = T.let(GROUPS.transform_values(&:dup), T::Hash[Symbol, TokenMap])
    end

    sig { params(name: T.any(String, Symbol), value: T.nilable(String)).returns(T.nilable(String)) }
    def color(name, value = nil)
      access(:color, name, value)
    end

    sig { params(name: T.any(String, Symbol), value: T.nilable(String)).returns(T.nilable(String)) }
    def font(name, value = nil)
      access(:font, name, value)
    end

    sig { params(name: T.any(String, Symbol), value: T.nilable(String)).returns(T.nilable(String)) }
    def spacing(name, value = nil)
      access(:spacing, name, value)
    end

    sig { params(name: T.any(String, Symbol), value: T.nilable(String)).returns(T.nilable(String)) }
    def radius(name, value = nil)
      access(:radius, name, value)
    end

    # Raise rather than interpolating nil into the CSS.
    sig { params(name: T.any(String, Symbol)).returns(String) }
    def color!(name)
      fetch!(:color, name)
    end

    sig { params(name: T.any(String, Symbol)).returns(String) }
    def font!(name)
      fetch!(:font, name)
    end

    sig { params(name: T.any(String, Symbol)).returns(String) }
    def spacing!(name)
      fetch!(:spacing, name)
    end

    PIXELS = /\A(?:0|\d*\.?\d+px)\z/
    # Any of the lengths, but not a factor inside `calc()`.
    UNITLESS = %r{\A[^(]*(?<![^\s/])[+-]?(?=[\d.]*[1-9])\d*\.?\d+(?![^\s/])}
    DETACHED_UNIT = /\d\s+(?:%|(?:px|pt|pc|r?em|ex|ch|v[wh]|in|cm|mm)\b)/i
    INVALID_LENGTH = T.let(Regexp.union(UNITLESS, DETACHED_UNIT), Regexp)
    LENGTH_GROUPS = T.let(%i[spacing radius].freeze, T::Array[Symbol])
    private_constant :PIXELS, :UNITLESS, :DETACHED_UNIT, :INVALID_LENGTH, :LENGTH_GROUPS

    # The grid computes in pixels: a spacing in another unit, or a negative one, raises.
    sig { params(name: T.any(String, Symbol)).returns(Rational) }
    def spacing_px(name)
      value = spacing!(name)
      raise ArgumentError, "spacing token #{name} must be in px and not negative, got #{value.inspect}" unless value.match?(PIXELS)

      value.delete_suffix('px').to_r
    end

    sig { params(name: T.any(String, Symbol)).returns(String) }
    def radius!(name)
      fetch!(:radius, name)
    end

    # Frozen snapshot: mutating the result can't bypass the DSL setters.
    sig { returns(T::Hash[Symbol, TokenMap]) }
    def to_h
      @stores.transform_values { |store| store.dup.freeze }.freeze
    end

    sig { params(groups: TokenMap).void }
    def load(**groups)
      groups.each do |group, values|
        values.each { |name, value| access(group, name, value) }
      end
    end

    # Every token with derived colors filled in; nil marks a derived token left unset.
    sig { returns(T::Hash[Symbol, T::Hash[Symbol, T.nilable(String)]]) }
    def resolved
      colors = DERIVED_COLORS.keys.to_h { |name| [name, color(name)] }
      @stores.merge(color: store_for(:color).merge(colors))
    end

    sig { params(variant: T.any(String, Symbol)).returns(ButtonStyle) }
    def button_style(variant)
      ButtonStyle.from(self, variant)
    end

    sig { returns(String) }
    def to_scss
      ScssSerializer.call(resolved)
    end

    private

    sig { params(group: Symbol).returns(TokenMap) }
    def store_for(group)
      @stores.fetch(group) { raise KeyError, "unknown token group #{group.inspect}" }
    end

    sig { params(group: Symbol, name: T.any(String, Symbol)).returns(String) }
    def fetch!(group, name)
      access(group, name, nil) || raise(KeyError, "unknown or unset #{group} token #{name.inspect}")
    end

    sig { params(group: Symbol, key: Symbol).returns(T.nilable(String)) }
    def derived(group, key)
      return unless group == :color

      source = DERIVED_COLORS[key]
      source && store_for(:color)[source]
    end

    sig { params(group: Symbol, name: T.any(String, Symbol), value: T.nilable(String)).returns(T.nilable(String)) }
    def access(group, name, value)
      store = store_for(group)
      key = name.to_sym
      return store.fetch(key) { derived(group, key) } if value.nil?
      # Emitted verbatim into SCSS — reject blanks that would yield broken CSS.
      raise ArgumentError, "token #{key} value must not be blank" if value.strip.empty?
      # Clients drop a whole declaration that holds such a length.
      if LENGTH_GROUPS.include?(group) && value.match?(INVALID_LENGTH)
        raise ArgumentError, "#{group} token #{key} needs a unit right after its number, got #{value.inspect}"
      end

      store[key] = value
    end
  end
end
