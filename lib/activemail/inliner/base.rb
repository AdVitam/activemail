# typed: strict
# frozen_string_literal: true

require 'sorbet-runtime'

require_relative '../errors'

module ActiveMail
  module Inliner
    # Extension point: the host can plug in its own inliner.
    class Base
      extend T::Sig
      extend T::Helpers

      abstract!

      sig { abstract.params(html: String).returns(String) }
      def inline(html); end
    end
  end
end
