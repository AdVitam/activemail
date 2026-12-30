# frozen_string_literal: true

# ActiveMail configuration. Works zero-config; uncomment to customize.
ActiveMail.configure do |config|
  # Template engine ActiveMail composes with for `.inky` views (`.inky-erb`,
  # `.inky-haml`, … are always available regardless of this default).
  # config.template_engine = :erb

  # Layout geometry.
  # config.column_count = 12
  # config.container_width = 600

  # CSS inliner: :premailer (default), :null, or a custom
  # ActiveMail::Inliner::Base subclass/instance.
  # config.inliner = :premailer

  # How malformed markup is handled: :warn (default), :ignore, or :raise.
  # config.on_parse_error = :warn

  # Design tokens. Configure literals here (the bridge only flows Ruby → SCSS).
  # config.tokens.color :primary, "#2a9d8f"
  # config.tokens.color :secondary, "#264653"
  # config.tokens.font :heading, "Georgia, serif"
  # config.tokens.spacing :lg, "32px"
  # config.tokens.radius :button, "6px"   # <cta>/.button corner radius
  # config.tokens.radius :box, "8px"       # <info-box> corner radius
  #
  # Outline secondary button (filled by default): give the secondary variant its
  # own text + border instead of just a fill.
  # config.tokens.color :secondary, "#ffffff"
  # config.tokens.color :secondary_text, "#0f4447"
  # config.tokens.color :secondary_border, "#6f8f91"
  #
  # Box-scoped colors (fall back to :background/:border/:text when unset).
  # config.tokens.color :info_box_background, "#fff7ef"
  #
  # Or configure everything in one block:
  # config.tokens.load(
  #   color: { primary: "#2a9d8f", secondary_text: "#0f4447" },
  #   radius: { button: "6px", box: "8px" }
  # )
end

# Register your own components (`rails g activemail:component PromoBox`). Rails reloads them:
# an initializer can only refer to them inside `to_prepare`.
# Rails.application.config.to_prepare do
#   ActiveMail.configuration.register_component "promo-box", Components::PromoBox
# end
