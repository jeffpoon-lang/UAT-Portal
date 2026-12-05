require "api_mail_delivery"

# Sends through Brevo (api.brevo.com). The sender must be verified in Brevo
# (Senders); no domain of your own is needed.
class BrevoDelivery < ApiMailDelivery
  ENDPOINT = URI("https://api.brevo.com/v3/smtp/email")

  def headers = { "api-key" => settings.fetch(:api_key) }

  def self.payload(mail)
    sender = mail[:from].addrs.first
    body = {
      sender: { email: sender.address, name: sender.display_name }.compact,
      to: Array(mail.to).map { |address| { email: address } },
      subject: mail.subject
    }
    body[:replyTo] = { email: Array(mail.reply_to).first } if mail.reply_to.present?
    body[:htmlContent] = part(mail, "text/html") if part(mail, "text/html")
    body[:textContent] = part(mail, "text/plain") if part(mail, "text/plain")
    body
  end
end
