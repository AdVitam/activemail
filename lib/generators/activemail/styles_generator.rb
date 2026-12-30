# frozen_string_literal: true

require 'rails/generators'

module ActiveMail
  module Generators
    class StylesGenerator < ::Rails::Generators::Base
      # Rails would derive `active_mail` from the module.
      namespace 'activemail:styles'
      desc 'Copy ActiveMail framework SCSS partials into the host app for customization'
      source_root File.expand_path('../../../app/assets/stylesheets/activemail', __dir__)

      TARGET_DIR = File.join('app', 'assets', 'stylesheets', 'activemail')

      # The token bridge goes with them: Sprockets only finds it next to the partials, and Sass ignores an .erb file.
      def copy_styles
        directory '.', TARGET_DIR
      end

      def show_readme
        say "\nEjected the ActiveMail SCSS partials to #{TARGET_DIR}.", :green
        say 'Token values come from Ruby (config.tokens.color/font/spacing). Without Sprockets,'
        say 'run `rake activemail:tokens:export` to write them to a static SCSS partial.'
      end
    end
  end
end
