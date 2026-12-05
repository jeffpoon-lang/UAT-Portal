require "net/http"
require "json"

# ActionMailer delivery method that sends through Brevo's HTTPS API.
# Render's free tier blocks outbound SMTP ports (25, 465, 587), so email has
# to go over 443. The sender must be verified in Brevo (Senders).
class BrevoDelivery
  class Error < StandardError; end

  ENDPOINT = URI("https://api.brevo.com/v3/smtp/email")

  attr_reader :settings

  def initialize(settings)
    @settings = settings
  end

  def deliver!(mail)
    request = Net::HTTP::Post.new(ENDPOINT)
    request["api-key"] = settings.fetch(:api_key)
    request["accept"] = "application/json"
    request["content-type"] = "application/json"
    request.body = JSON.generate(self.class.payload(mail))

    response = Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: 10, read_timeout: 20) { |http| http.request(request) }
    raise Error, "Brevo #{response.code}: #{response.body.to_s.first(300)}" unless response.is_a?(Net::HTTPSuccess)

    response
  end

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

  def self.part(mail, type)
    found = mail.multipart? ? mail.all_parts.find { |p| p.mime_type == type } : (mail if mail.mime_type == type)
    found&.decoded
  end
end
