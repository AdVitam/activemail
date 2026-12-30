# typed: strong
# frozen_string_literal: true

# Hand-written shim: premailer loads its API lazily, so `tapioca gem premailer`
# produces an empty RBI. Only the surface the adapter touches is declared.
class Premailer
  sig { params(html: String, options: T.untyped).void }
  def initialize(html, **options); end

  sig { returns(String) }
  def to_inline_css; end

  sig { returns(T.untyped) }
  def processed_doc; end

  sig { returns(T::Boolean) }
  def xhtml?; end

  protected

  sig { void }
  def load_css_from_html!; end

  public

  module Warnings
    NONE = 0
  end
end
