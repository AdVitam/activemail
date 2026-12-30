# typed: strict
# frozen_string_literal: true

require 'digest'
require 'premailer'
require 'sorbet-runtime'

require_relative '../../libxml'

module ActiveMail
  module Inliner
    class Premailer < Base
      # Premailer re-parses every <style> block with css_parser on each email; the framework
      # CSS never changes between two emails, so its rule sets are parsed once per fingerprint.
      class Document < ::Premailer
        extend T::Sig

        # Mirrors the parser Premailer builds for these options.
        PARSER_OPTIONS = T.let(
          { absolute_paths: true, import: true, io_exceptions: false, rule_set_exceptions: true, allow_local_network: false }.freeze,
          T::Hash[Symbol, T.untyped]
        )

        # FIFO-bounded and thread-safe: mailers render from several threads and a dev reload
        # compiles new CSS under a new fingerprint.
        class RuleSetCache
          extend T::Sig

          LIMIT = 16

          sig { void }
          def initialize
            @entries = T.let({}, T::Hash[T.untyped, T.untyped])
            @mutex = T.let(Mutex.new, Mutex)
          end

          sig { params(key: T.untyped, block: T.proc.returns(T.untyped)).returns(T.untyped) }
          def fetch(key, &block)
            @mutex.synchronize { @entries[key] } || store(key, block.call)
          end

          sig { void }
          def clear
            @mutex.synchronize { @entries.clear }
          end

          sig { returns(Integer) }
          def size
            @mutex.synchronize { @entries.size }
          end

          private

          sig { params(key: T.untyped, value: T.untyped).returns(T.untyped) }
          def store(key, value)
            @mutex.synchronize do
              @entries[key] = value
              @entries.shift while @entries.size > LIMIT
            end
            value
          end
        end

        # css_parser splits `:not(.a, .b, .c)` and `[title="a, b"]` at their commas: `.b` alone would get the style.
        module WholeSelectors
          extend T::Sig

          sig { params(selectors: T::Array[String]).void }
          def self.rejoin(selectors)
            depth = 0
            groups = selectors.slice_after { |part| (depth += part.count('([') - part.count(')]')) <= 0 }
            selectors.replace(groups.map { |parts| parts.join(', ') })
          end

          # Premailer splits them again when it collects the rules it leaves in the <style>.
          sig { params(doc: T.untyped, rules: T.untyped).returns(T.untyped) }
          def write_unmergable_css_rules(doc, rules)
            rules.each_rule_set { |rule_set, _media_types| WholeSelectors.rejoin(rule_set.selectors) }
            super
          end
        end

        class CachedParser < ::CssParser::Parser
          extend T::Sig

          # Premailer inlines the rules of a media type without a condition, whatever the type.
          SCREENLESS = /\A(?:(?:only )?(?:print|speech)|not (?:screen|all))\z/i

          # css_parser only splits a list of media types at a comma followed by a space, which minifiers remove.
          MEDIA_QUERIES = /@media[^{;]*/i

          sig { params(block: String, options: T::Hash[Symbol, T.untyped]).void }
          def add_block!(block, options = {})
            Document.rule_sets.fetch([Digest::SHA256.hexdigest(block), options]) { parse(block, options) }.each do |rule_set, media_types|
              add_rule_set!(rule_set, media_types)
            end
          end

          private

          sig { params(block: String, options: T::Hash[Symbol, T.untyped]).returns(T::Array[T.untyped]) }
          def parse(block, options)
            parser = ::CssParser::Parser.new(PARSER_OPTIONS)
            parser.add_block!(block.gsub(MEDIA_QUERIES) { |queries| queries.gsub(/,\s*/, ', ') }, options)
            rule_sets = T.let([], T::Array[T.untyped])
            parser.each_rule_set do |rule_set, media_types|
              WholeSelectors.rejoin(rule_set.selectors)
              rule_sets << [rule_set, keep_off_screen(media_types)]
            end
            rule_sets
          end

          # An always true condition leaves them in the <style>.
          sig { params(media_types: T::Array[Symbol]).returns(T::Array[Symbol]) }
          def keep_off_screen(media_types)
            return media_types unless media_types.all? { |type| type.match?(SCREENLESS) }

            media_types.map { |type| :"#{type} and (min-width: 0)" }
          end
        end

        # Premailer serializes with libxml2 formatting and exposes no option for it.
        module CompactOutput
          extend T::Sig

          SHORT_HEX = /\A#(\h)(\h)(\h)\z/

          sig { params(options: T::Hash[Symbol, T.untyped]).returns(String) }
          def to_html(options = {})
            expand_bgcolors
            super(options.merge(save_with: Libxml::COMPACT_HTML))
          end

          private

          # Sass shortens colours to three digits, which old HTML attributes do not reliably support.
          sig { void }
          def expand_bgcolors
            T.unsafe(self).xpath('//@bgcolor').each { |color| color.value = color.value.sub(SHORT_HEX, '#\1\1\2\2\3\3') }
          end
        end

        sig { returns(RuleSetCache) }
        def self.rule_sets
          @rule_sets ||= T.let(RuleSetCache.new, T.nilable(RuleSetCache))
        end

        # An XHTML output would escape the `>` of the <style>, and Gmail drops a block it cannot parse.
        sig { returns(T::Boolean) }
        def xhtml? = false

        SCREEN = /(?:\A|,)\s*(?:(?:only\s+)?(?:screen|all))?\s*(?:,|\z)/i
        private_constant :SCREEN

        protected

        # Last step of the constructor: Premailer exposes no hook for its parser nor for its output.
        sig { void }
        def load_css_from_html!
          processed_doc.extend(CompactOutput)
          extend(WholeSelectors)

          move_media_into_css
          T.unsafe(self).instance_variable_set(:@css_parser, CachedParser.new(PARSER_OPTIONS))
          super
        end

        private

        # Premailer ignores the attribute: it would inline the rules for every screen.
        # `content` would be blank for rules wrapped in `<!-- -->`; `inner_html` is in the encoding of the document.
        sig { void }
        def move_media_into_css
          processed_doc.css('style[media]:not([data-premailer="ignore"])').each do |style|
            css = style.inner_html.encode(Encoding::UTF_8)
            if !css.match?(/@media/i)
              style.content = "@media #{style['media']} {#{css}}"
            elsif !style['media'].match?(SCREEN)
              # css_parser forgets the outer query after a nested one: delivered as written.
              style['data-premailer'] = 'ignore'
            end
          end
        end
      end
    end
  end
end
