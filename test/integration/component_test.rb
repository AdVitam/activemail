# frozen_string_literal: true

require 'test_helper'
require 'fileutils'
require 'rails/generators'
require 'generators/activemail/component_generator'
require 'generators/activemail/install_generator'
require_relative 'support/dummy_runner'

# Follows the instructions of the generators in an application of its own.
class ComponentIntegrationTest < Minitest::Test
  TO_PREPARE = /^Rails\.application\.config\.to_prepare do\n.*?^end$/m

  def test_the_instructions_of_the_component_generator_register_a_reloadable_component
    assert_registered { |output, _initializer| output[TO_PREPARE] }
  end

  def test_the_example_of_the_generated_initializer_registers_a_reloadable_component
    assert_registered { |_output, initializer| initializer.gsub(/^# ?/, '')[TO_PREPARE] }
  end

  private

  def assert_registered
    Dir.mktmpdir do |dir|
      output, = capture_io do
        ActiveMail::Generators::InstallGenerator.start([], destination_root: dir)
        ActiveMail::Generators::ComponentGenerator.start(['PromoBox'], destination_root: dir)
      end
      initializer = File.join(dir, 'config', 'initializers', 'activemail.rb')
      File.write(initializer, "\n#{yield(output, File.read(initializer))}", mode: 'a')

      result = DummyRunner.run('dummy_component', 'ACTIVEMAIL_APP_ROOT' => dir)

      assert_match(/<table class="promo-box"/, result['booted'])
      assert_match(/<table class="edited"/, result['reloaded'])
    end
  end
end
