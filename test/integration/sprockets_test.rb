# frozen_string_literal: true

require 'test_helper'
require_relative 'support/dummy_runner'
require 'rails/generators'
require 'generators/activemail/styles_generator'

class SprocketsIntegrationTest < Minitest::Test
  include DummyAppAssertions

  def test_compiles_and_inlines_from_the_live_environment
    Dir.mktmpdir do |dir|
      result = DummyRunner.run('dummy_sprockets', 'ACTIVEMAIL_ASSETS_DIR' => dir)

      assert_equal 'ActiveMail::AssetPipeline::Sprockets', result['pipeline']
      assert_inlined_single_pass_mail(result)
      assert_untouched_and_failing_cases(result)
      assert_every_preview_listed(result)
      assert_rake_tasks_loaded_once(result)
      assert_generators_found_by_their_documented_name(result)
    end
  end

  def test_inlines_from_the_precompiled_manifest
    Dir.mktmpdir do |dir|
      DummyRunner.run('dummy_sprockets', 'ACTIVEMAIL_ASSETS_DIR' => dir, 'ACTIVEMAIL_PRECOMPILE_ONLY' => '1')
      result = DummyRunner.run('dummy_sprockets', 'ACTIVEMAIL_ASSETS_DIR' => dir, 'ACTIVEMAIL_PRECOMPILED' => '1')

      assert_inlined_single_pass_mail(result)
    end
  end

  def test_compiles_the_ejected_partials_without_another_step
    Dir.mktmpdir do |dir|
      ActiveMail::Generators::StylesGenerator.start(['--quiet'], destination_root: dir)
      assets = File.join(dir, 'app', 'assets')
      File.write(File.join(assets, 'stylesheets', 'activemail', 'activemail.scss'), "\n.button { margin-top: 7px; }\n", mode: 'a')
      result = DummyRunner.run('dummy_sprockets', 'ACTIVEMAIL_ASSETS_DIR' => dir, 'ACTIVEMAIL_EJECTED_DIR' => assets)

      assert_inlined_single_pass_mail(result)
      assert_includes result['welcome']['html'], 'margin-top: 7px'
    end
  end
end
