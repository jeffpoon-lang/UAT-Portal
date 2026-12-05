require "brevo_delivery"
require "resend_delivery"

# Registered here rather than via config.action_mailer.*_settings: the
# environment's mailer config is applied before this hook runs, so those
# setters would not exist yet and boot would fail.
ActiveSupport.on_load(:action_mailer) do
  add_delivery_method :brevo, BrevoDelivery, api_key: ENV["BREVO_API_KEY"]
  add_delivery_method :resend, ResendDelivery, api_key: ENV["RESEND_API_KEY"]
end
