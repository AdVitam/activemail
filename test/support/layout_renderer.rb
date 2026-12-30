# frozen_string_literal: true

require 'fileutils'
require 'minitest/mock'
require 'tmpdir'
# ActionView 7.1 references URI without requiring it (NameError on Ruby 3.3+ outside a full Rails app).
require 'uri'
require 'action_view'
require 'action_view/base'
require 'activemail/rails/template_handler'
require 'activemail/rails/rendering'
require 'activemail/asset_pipeline'
require File.expand_path('../../app/helpers/active_mail/styles_helper', __dir__)
require File.expand_path('../../app/helpers/active_mail/preheader_helper', __dir__)

# Renders a view inside the engine's layouts as a mailer would, without booting an app.
module LayoutRenderer
  ENGINE_VIEWS = File.expand_path('../../app/views', __dir__)

  def render_layout(view:, css: nil, assets: FakeAssets.new(css), layout: 'layouts/activemail/mailer', templates: {})
    Dir.mktmpdir do |dir|
      { 'mailers/sample.html.inky-erb' => view, **templates }.each do |path, content|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), content)
      end
      context = ActionView::Base.with_empty_template_cache.new(ActionView::LookupContext.new([dir, ENGINE_VIEWS]), {}, nil)
      context.extend(ActiveMail::StylesHelper, ActiveMail::PreheaderHelper, MessageStub)

      ActiveMail::AssetPipeline.stub(:current, assets) do
        ActiveMail::Rails::Rendering.scoped { context.render(template: 'mailers/sample', layout: layout) }
      end
    end
  end
end
