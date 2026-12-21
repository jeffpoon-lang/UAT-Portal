require "net/http"
require "openssl"

# Stripe 訂閱同步（Webhook 驗簽＋自動更新 RetainerPlan）同 Customer Portal Session。
#
# 設定（皆為可選，冇設定時優雅降級唔影響系統其餘功能）：
# - STRIPE_SECRET_KEY：呼叫 Billing Portal Session API
# - STRIPE_WEBHOOK_SECRET：驗證 POST /webhooks/stripe 嘅 Stripe-Signature
class StripeService
  class Error < StandardError; end
  class ConfigurationError < Error; end
  class SignatureError < Error; end

  BILLING_PORTAL_SESSIONS_URL = URI("https://api.stripe.com/v1/billing_portal/sessions")
  DEFAULT_WEBHOOK_TOLERANCE = 300
  HANDLED_EVENTS = %w[
    customer.subscription.updated
    customer.subscription.paused
    customer.subscription.resumed
    customer.subscription.deleted
  ].freeze

  def self.billing_configured? = ENV["STRIPE_SECRET_KEY"].present?
  def self.webhook_configured? = ENV["STRIPE_WEBHOOK_SECRET"].present?

  # 驗證 Stripe-Signature header（OpenSSL HMAC-SHA256 + timestamp 防 replay）
  def self.verify_webhook_signature!(payload:, signature_header:, secret: ENV["STRIPE_WEBHOOK_SECRET"],
                                       tolerance: DEFAULT_WEBHOOK_TOLERANCE, now: Time.current)
    raise ConfigurationError, "未設定 STRIPE_WEBHOOK_SECRET" if secret.blank?
    raise SignatureError, "缺少 Stripe-Signature header" if signature_header.blank?

    timestamp, v1_signatures = parse_signature_header(signature_header)
    raise SignatureError, "Stripe-Signature 格式唔啱" if timestamp.nil? || v1_signatures.empty?
    raise SignatureError, "Stripe-Signature 已過期" if (now.to_i - timestamp).abs > tolerance

    expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{payload}")
    matched = v1_signatures.any? do |sig|
      sig.bytesize == expected.bytesize && ActiveSupport::SecurityUtils.secure_compare(sig, expected)
    end
    raise SignatureError, "Stripe-Signature 驗證失敗" unless matched

    true
  end

  # 冪等處理訂閱事件，重複 webhook 唔會報錯或重複寫入
  def self.process_webhook_event!(event)
    event_type = event["type"].to_s
    return { handled: false, reason: :ignored_event } unless HANDLED_EVENTS.include?(event_type)

    subscription = event.dig("data", "object")
    return { handled: false, reason: :missing_subscription } unless subscription.is_a?(Hash)

    subscription_id = subscription["id"].to_s.strip.presence
    customer_id = subscription["customer"].to_s.strip.presence
    plan = find_plan(subscription_id: subscription_id, customer_id: customer_id)
    return { handled: false, reason: :plan_not_found } unless plan

    event_date = event["created"].present? ? Time.zone.at(event["created"].to_i).to_date : Date.current

    plan.with_lock do
      sync_plan_from_event!(plan, event_type: event_type, subscription: subscription,
                                  subscription_id: subscription_id, event_date: event_date)
    end

    { handled: true, retainer_plan_id: plan.id, stripe_status: plan.stripe_status }
  end

  def self.create_billing_portal_session(customer_id:, return_url:, http: nil, api_key: ENV["STRIPE_SECRET_KEY"])
    raise ConfigurationError, "未設定 STRIPE_SECRET_KEY" if api_key.blank?
    raise Error, "客戶未綁定 Stripe Customer ID" if customer_id.blank?

    requester = http || method(:post_form)
    data = requester.call(BILLING_PORTAL_SESSIONS_URL, { customer: customer_id, return_url: return_url }, api_key)
    url = data["url"].to_s
    raise Error, "Stripe 返回無效嘅管理連結" unless valid_stripe_portal_url?(url)

    url
  end

  def self.parse_signature_header(header)
    timestamp = nil
    v1_signatures = []

    header.to_s.split(",").each do |part|
      key, value = part.strip.split("=", 2)
      next if key.blank? || value.blank?

      if key == "t"
        return [ nil, [] ] unless value.match?(/\A\d+\z/)

        timestamp = value.to_i
      elsif key == "v1"
        v1_signatures << value
      end
    end

    [ timestamp, v1_signatures ]
  end
  private_class_method :parse_signature_header

  def self.find_plan(subscription_id:, customer_id:)
    (subscription_id.present? && RetainerPlan.find_by(stripe_subscription_id: subscription_id)) ||
      (customer_id.present? && RetainerPlan.find_by(stripe_customer_id: customer_id)) ||
      nil
  end
  private_class_method :find_plan

  def self.sync_plan_from_event!(plan, event_type:, subscription:, subscription_id:, event_date:)
    attrs = {}
    attrs[:stripe_subscription_id] = subscription_id if subscription_id.present? && plan.stripe_subscription_id.blank?

    new_status = resolved_stripe_status(event_type, subscription, fallback: plan.stripe_status)
    attrs[:stripe_status] = new_status if new_status.present?
    plan.update!(attrs) if attrs.any?

    case event_type
    when "customer.subscription.paused"
      sync_pause!(plan, on: event_date)
    when "customer.subscription.resumed"
      sync_resume!(plan, on: event_date)
    when "customer.subscription.deleted"
      sync_cancel!(plan, on: event_date)
    when "customer.subscription.updated"
      sync_updated!(plan, subscription: subscription, on: event_date)
    end
  end
  private_class_method :sync_plan_from_event!

  def self.resolved_stripe_status(event_type, subscription, fallback:)
    explicit = subscription["status"].to_s.strip.presence
    return explicit if explicit.present?

    case event_type
    when "customer.subscription.paused" then "paused"
    when "customer.subscription.resumed" then "active"
    when "customer.subscription.deleted" then "canceled"
    else fallback
    end
  end
  private_class_method :resolved_stripe_status

  def self.sync_updated!(plan, subscription:, on:)
    status = subscription["status"].to_s
    if status == "canceled"
      sync_cancel!(plan, on: on)
    elsif status == "paused" || subscription["pause_collection"].present?
      sync_pause!(plan, on: on)
    elsif status == "active" && subscription["pause_collection"].blank?
      sync_resume!(plan, on: on)
    end
  end
  private_class_method :sync_updated!

  def self.sync_pause!(plan, on:)
    return if plan.paused?

    if plan.pauses_in_year(on.year) >= RetainerPlan::MAX_PAUSES_PER_YEAR
      Rails.logger.warn("Stripe webhook pause skipped for RetainerPlan##{plan.id}: yearly pause limit reached")
      return
    end

    plan.pause!(on: on, reason: "Stripe 訂閱暫停")
  end
  private_class_method :sync_pause!

  def self.sync_resume!(plan, on:)
    pause = plan.current_pause
    return unless pause

    plan.resume!(on: [ on, pause.paused_on ].max)
  end
  private_class_method :sync_resume!

  def self.sync_cancel!(plan, on:)
    return if plan.notice_given?

    plan.give_notice!(by: :client, on: on)
  end
  private_class_method :sync_cancel!

  def self.valid_stripe_portal_url?(url)
    uri = URI.parse(url)
    uri.is_a?(URI::HTTPS) && uri.host.present? && (uri.host == "billing.stripe.com" || uri.host.end_with?(".stripe.com"))
  rescue URI::InvalidURIError
    false
  end
  private_class_method :valid_stripe_portal_url?

  def self.post_form(uri, params, api_key)
    req = Net::HTTP::Post.new(uri)
    req["Authorization"] = "Bearer #{api_key}"
    req.set_form_data(params)

    res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) { |h| h.request(req) }
    data = JSON.parse(res.body)
    unless res.is_a?(Net::HTTPSuccess)
      message = data.dig("error", "message").presence || "HTTP #{res.code}"
      raise Error, "Stripe API 錯誤：#{message}"
    end
    data
  rescue JSON::ParserError
    raise Error, "Stripe API 返回嘅唔係有效 JSON"
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    raise Error, "連唔到 Stripe：#{e.class.name.demodulize}"
  end
  private_class_method :post_form
end
