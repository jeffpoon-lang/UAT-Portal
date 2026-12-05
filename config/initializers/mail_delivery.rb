require "brevo_delivery"

# Registered here rather than via config.action_mailer.brevo_settings: the
# environment's mailer config is applied before this hook runs, so a
# brevo_settings= setter would not exist yet and boot would fail.
ActiveSupport.on_load(:action_mailer) do
  add_delivery_method :brevo, BrevoDelivery, api_key: ENV["BREVO_API_KEY"]
end
