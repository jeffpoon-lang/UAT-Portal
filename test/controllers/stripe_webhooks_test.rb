require "test_helper"

class StripeWebhooksTest < ActionDispatch::IntegrationTest
  WEBHOOK_SECRET = "whsec_integration_test_secret"

  setup do
    @client = clients(:yoga)
    @plan = @client.create_retainer_plan!(
      plan_mode: :buffet,
      monthly_fee_hkd: 9800,
      included_rounds: 0,
      extra_round_hkd: 0,
      starts_on: Date.new(2026, 1, 1),
      notice_days: 30,
      stripe_customer_id: "cus_live_001",
      stripe_subscription_id: "sub_live_001",
      stripe_status: "active"
    )
  end

  test "returns 503 when STRIPE_WEBHOOK_SECRET is not set" do
    with_env("STRIPE_WEBHOOK_SECRET" => nil) do
      post webhooks_stripe_path, params: "{}", headers: { "CONTENT_TYPE" => "application/json" }
      assert_response :service_unavailable
      assert_equal false, response.parsed_body["ok"]
    end
  end

  test "rejects missing, tampered, expired signatures, and bad JSON" do
    with_env("STRIPE_WEBHOOK_SECRET" => WEBHOOK_SECRET) do
      payload = JSON.generate(
        id: "evt_bad",
        type: "customer.subscription.paused",
        created: Time.current.to_i,
        data: { object: { id: "sub_live_001", customer: "cus_live_001", status: "paused" } }
      )

      post webhooks_stripe_path, params: payload, headers: { "CONTENT_TYPE" => "application/json" }
      assert_response :bad_request

      post webhooks_stripe_path,
           params: payload,
           headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=#{Time.current.to_i},v1=deadbeef" }
      assert_response :bad_request

      expired_ts = 10.minutes.ago.to_i
      post webhooks_stripe_path,
           params: payload,
           headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => sign(payload, timestamp: expired_ts) }
      assert_response :bad_request

      bad_json = "not-json"
      post webhooks_stripe_path,
           params: bad_json,
           headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => sign(bad_json) }
      assert_response :bad_request
      assert_not @plan.reload.paused?
    end
  end

  test "syncs pause, resume, updated, and deleted events idempotently" do
    with_env("STRIPE_WEBHOOK_SECRET" => WEBHOOK_SECRET) do
      now = Time.current.to_i

      # Pause + duplicate replay
      pause_payload = JSON.generate(
        id: "evt_pause",
        type: "customer.subscription.paused",
        created: now,
        data: { object: { id: "sub_live_001", customer: "cus_live_001", status: "paused" } }
      )
      assert_difference -> { @plan.retainer_pauses.count }, 1 do
        post_signed_webhook(pause_payload, timestamp: now)
        assert_response :success
        post_signed_webhook(pause_payload, timestamp: now)
        assert_response :success
      end
      assert @plan.reload.paused?
      assert_equal "paused", @plan.stripe_status

      # Resume + duplicate replay
      resume_payload = JSON.generate(
        id: "evt_resume",
        type: "customer.subscription.resumed",
        created: now,
        data: { object: { id: "sub_live_001", customer: "cus_live_001", status: "active" } }
      )
      post_signed_webhook(resume_payload, timestamp: now)
      assert_response :success
      post_signed_webhook(resume_payload, timestamp: now)
      assert_response :success
      assert_not @plan.reload.paused?
      assert_equal "active", @plan.stripe_status

      # Updated status -> past_due
      updated_payload = JSON.generate(
        id: "evt_update",
        type: "customer.subscription.updated",
        created: now,
        data: { object: { id: "sub_live_001", customer: "cus_live_001", status: "past_due" } }
      )
      post_signed_webhook(updated_payload, timestamp: now)
      assert_response :success
      assert_equal "past_due", @plan.reload.stripe_status

      # Deleted -> give_notice! + duplicate replay
      deleted_payload = JSON.generate(
        id: "evt_delete",
        type: "customer.subscription.deleted",
        created: now,
        data: { object: { id: "sub_live_001", customer: "cus_live_001", status: "canceled" } }
      )
      post_signed_webhook(deleted_payload, timestamp: now)
      assert_response :success
      assert @plan.reload.notice_given?
      assert @plan.notice_by_client?
      assert_equal "canceled", @plan.stripe_status
      assert @plan.handover_items.any?

      post_signed_webhook(deleted_payload, timestamp: now)
      assert_response :success
      assert_equal RetainerPlan::DEFAULT_HANDOVER_ITEMS.size, @plan.handover_items.count
    end
  end

  private
    def sign(payload, timestamp: Time.current.to_i)
      digest = OpenSSL::HMAC.hexdigest("SHA256", WEBHOOK_SECRET, "#{timestamp}.#{payload}")
      "t=#{timestamp},v1=#{digest}"
    end

    def post_signed_webhook(payload, timestamp: Time.current.to_i)
      post webhooks_stripe_path,
           params: payload,
           headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => sign(payload, timestamp: timestamp) }
    end

    def with_env(overrides)
      previous = overrides.keys.index_with { |k| ENV[k] }
      overrides.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
      yield
    ensure
      previous.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    end
end
