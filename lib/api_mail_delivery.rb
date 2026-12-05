require "net/http"
require "json"

# Base for ActionMailer delivery methods that send through an email
# provider's HTTPS API. Render's free tier blocks outbound SMTP ports
# (25, 465, 587), so email has to go over 443. Subclasses supply the
# endpoint, auth headers and JSON payload.
class ApiMailDelivery
  class Error < StandardError; end

  attr_reader :settings

  def initialize(settings)
    @settings = settings
  end

  def deliver!(mail)
    endpoint = self.class::ENDPOINT
    request = Net::HTTP::Post.new(endpoint)
    headers.each { |name, value| request[name] = value }
    request["accept"] = "application/json"
    request["content-type"] = "application/json"
    request.body = JSON.generate(self.class.payload(mail))

    response = Net::HTTP.start(endpoint.host, endpoint.port, use_ssl: true, open_timeout: 10, read_timeout: 20) { |http| http.request(request) }
    raise Error, "#{self.class.name} #{response.code}: #{response.body.to_s.first(300)}" unless response.is_a?(Net::HTTPSuccess)

    response
  end

  def self.part(mail, type)
    found = mail.multipart? ? mail.all_parts.find { |p| p.mime_type == type } : (mail if mail.mime_type == type)
    found&.decoded
  end
end
