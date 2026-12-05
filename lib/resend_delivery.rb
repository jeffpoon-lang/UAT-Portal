require "api_mail_delivery"

# Sends through Resend (api.resend.com). The From address must be on a
# domain verified in Resend (DNS records); without one, Resend only
# delivers to the account owner's own email.
class ResendDelivery < ApiMailDelivery
  ENDPOINT = URI("https://api.resend.com/emails")

  def headers = { "authorization" => "Bearer #{settings.fetch(:api_key)}" }

  def self.payload(mail)
    body = { from: mail[:from].value, to: Array(mail.to), subject: mail.subject }
    body[:reply_to] = Array(mail.reply_to) if mail.reply_to.present?
    body[:html] = part(mail, "text/html") if part(mail, "text/html")
    body[:text] = part(mail, "text/plain") if part(mail, "text/plain")
    body
  end
end
