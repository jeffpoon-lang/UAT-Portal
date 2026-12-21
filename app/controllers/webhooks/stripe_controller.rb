# 接收 Stripe 訂閱 webhook（免登入、免 CSRF，改用 Stripe-Signature HMAC 驗證）
class Webhooks::StripeController < ApplicationController
  allow_unauthenticated_access
  skip_forgery_protection

  def create
    payload = request.raw_post
    StripeService.verify_webhook_signature!(
      payload: payload,
      signature_header: request.headers["Stripe-Signature"]
    )

    event = JSON.parse(payload)
    raise JSON::ParserError, "payload 必須係 JSON object" unless event.is_a?(Hash)

    result = StripeService.process_webhook_event!(event)
    render json: { ok: true }.merge(result), status: :ok
  rescue StripeService::ConfigurationError => e
    render json: { ok: false, error: e.message }, status: :service_unavailable
  rescue StripeService::SignatureError => e
    render json: { ok: false, error: e.message }, status: :bad_request
  rescue JSON::ParserError
    render json: { ok: false, error: "無效嘅 JSON payload" }, status: :bad_request
  end
end
