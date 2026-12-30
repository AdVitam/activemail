# typed: strict
# frozen_string_literal: true

require 'nokogiri'
require 'sorbet-runtime'

module ActiveMail
  module Libxml
    extend T::Sig

    # libxml2 formatting adds a newline after each block: between two inline-block columns it
    # renders as a space and wraps the line.
    COMPACT_HTML = T.let(Nokogiri::XML::Node::SaveOptions::DEFAULT_HTML & ~Nokogiri::XML::Node::SaveOptions::FORMAT, Integer)
    COMPACT_XHTML = T.let(Nokogiri::XML::Node::SaveOptions::DEFAULT_XHTML & ~Nokogiri::XML::Node::SaveOptions::FORMAT, Integer)

    UNKNOWN_TAG_CODE = 801

    # The component markup repeats the id of the node it replaces, which libxml2 still has registered.
    ID_REDEFINED_CODE = 513

    # libxml2 < 2.14 reports every non-HTML4 tag as 801 and >= 2.14 never does: unknown tags are detected by name.
    sig { params(errors: T::Array[Nokogiri::XML::SyntaxError]).returns(T::Array[Nokogiri::XML::SyntaxError]) }
    def self.markup_errors(errors)
      errors.reject { |error| error.code == UNKNOWN_TAG_CODE }
    end

    sig { params(name: String).returns(T::Boolean) }
    def self.known_html_tag?(name)
      !Nokogiri::HTML4::ElementDescription[name].nil?
    end
  end
end
