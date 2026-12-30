# frozen_string_literal: true

require 'json'
require 'rails'
require 'action_mailer/railtie'
require 'activemail'

class DummyComponent < Rails::Application
  config.root = ENV.fetch('ACTIVEMAIL_APP_ROOT')
  config.load_defaults Rails::VERSION::STRING.to_f
  config.eager_load = false
  config.enable_reloading = true
  config.secret_key_base = 'dummy'
  config.logger = Logger.new(nil)
end

Rails.application.initialize!

transpile = -> { ActiveMail::Core.new.transpile('<promo-box>x</promo-box>') }
result = { 'booted' => transpile.call }

component = Rails.root.join('app/mailers/components/promo_box.rb')
component.write(component.read.sub('classes: "promo-box"', 'classes: "edited"'))
Rails.application.reloader.reload!
result['reloaded'] = transpile.call

puts "PROBE_JSON:#{JSON.generate(result)}"
