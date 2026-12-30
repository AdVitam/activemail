# frozen_string_literal: true

require 'rails/generators'
require 'rails/generators/named_base'

module ActiveMail
  module Generators
    class ComponentGenerator < ::Rails::Generators::NamedBase
      # Rails would derive `active_mail` from the module.
      namespace 'activemail:component'
      desc 'Scaffold an ActiveMail component class (rails g activemail:component Cta)'
      source_root File.join(File.dirname(__FILE__), 'templates')

      def create_component
        template 'component.rb.tt', File.join('app', 'mailers', 'components', "#{file_name}.rb")
      end

      def show_register_snippet
        say "\nRegister the component in config/initializers/activemail.rb, outside ActiveMail.configure:", :green
        say register_snippet
        say '(top-level Components:: — rename the module if it collides in your app)', :yellow
        say "\nThen use <#{tag_name}>…</#{tag_name}> in your ActiveMail views.\n"
      end

      private

      # Rails raises on a reloadable constant that an initializer reads outside `to_prepare`.
      def register_snippet
        <<~RUBY
          Rails.application.config.to_prepare do
            ActiveMail.configuration.register_component "#{tag_name}", Components::#{class_name}
          end
        RUBY
      end

      # Tag = kebab-cased class name, matching the gem's component naming.
      def tag_name
        file_name.tr('_', '-')
      end
    end
  end
end
