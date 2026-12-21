require "test_helper"

class StripeServiceTest < ActiveSupport::TestCase
  SECRET = "whsec_test_secret_123"

  setup do
    @client = clients(:yoga)
    @plan = @client.create_retainer_plan!(
      plan_mode: :buffet,
      monthly_fee_hkd: 9800,
      included_rounds: 0,
      extra_round_hkd: 0,
      starts_on: Date.new(2026, 1, 1),
      notice_days: 30,
      stripe_customer_id: "cus_test_001",
      stripe_subscription_id: "sub_test_001",
      stripe_status: "active"
    )
  end

  def sign_payload(payload, timestamp: Time.current.to_i, secret: SECRET)
    sig = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{payload}")
    "t=#{timestamp},v1=#{sig}"
  end

  test "verify_webhook_signature! accepts valid signature including rotated v1 list" do
    now = Time.zone.at(1_700_000_000)
    payload = '{"id":"evt_1"}'
    valid_sig = OpenSSL::HMAC.hexdigest("SHA256", SECRET, "#{now.to_i}.#{payload}")
    header = "t=#{now.to_i},v1=old_sig,v1=#{valid_sig}"

    assert StripeService.verify_webhook_signature!(
      payload: payload, signature_header: header, secret: SECRET, now: now
    )
  end

  test "verify_webhook_signature! rejects missing secret, bad format, tampered payload, and expired timestamp" do
    now = Time.zone.at(1_700_000_000)
    payload = '{"id":"evt_1"}'
    valid_header = sign_payload(payload, timestamp: now.to_i)

    assert_raises(StripeService::ConfigurationError) do
      StripeService.verify_webhook_signature!(payload: payload, signature_header: valid_header, secret: "", now: now)
    end

    assert_raises(StripeService::SignatureError) do
      StripeService.verify_webhook_signature!(payload: payload, signature_header: nil, secret: SECRET, now: now)
    end

    assert_raises(StripeService::SignatureError) do
      StripeService.verify_webhook_signature!(payload: payload, signature_header: "t=abc,v1=123", secret: SECRET, now: now)
    end

    assert_raises(StripeService::SignatureError) do
      StripeService.verify_webhook_signature!(payload: '{"id":"tampered"}', signature_header: valid_header, secret: SECRET, now: now)
    end

    expired_header = sign_payload(payload, timestamp: now.to_i - 301)
    assert_raises(StripeService::SignatureError) do
      StripeService.verify_webhook_signature!(payload: payload, signature_header: expired_header, secret: SECRET, now: now)
    end
  end

  test "create_billing_portal_session validates config and returns Stripe URL without network" do
    assert_raises(StripeService::ConfigurationError) do
      StripeService.create_billing_portal_session(customer_id: "cus_test_001", return_url: "https://example.test/portal/retainer", api_key: nil)
    end

    assert_raises(StripeService::Error) do
      StripeService.create_billing_portal_session(customer_id: "", return_url: "https://example.test/portal/retainer", api_key: "sk_test_123")
    end

    calls = []
    fake_http = ->(uri, params, api_key) {
      calls << [ uri.to_s, params, api_key ]
      { "url" => "https://billing.stripe.com/p/session/test_abc" }
    }

    url = StripeService.create_billing_portal_session(
      customer_id: "cus_test_001",
      return_url: "https://uat.sitesquirrels.com/portal/retainer",
      http: fake_http,
      api_key: "sk_test_123"
    )

    assert_equal "https://billing.stripe.com/p/session/test_abc", url
    assert_equal [ "https://api.stripe.com/v1/billing_portal/sessions",
                   { customer: "cus_test_001", return_url: "https://uat.sitesquirrels.com/portal/retainer" },
                   "sk_test_123" ], calls.first

    bad_http = ->(*) { { "url" => "https://evil.example/phish" } }
    assert_raises(StripeService::Error) do
      StripeService.create_billing_portal_session(
        customer_id: "cus_test_001",
        return_url: "https://uat.sitesquirrels.com/portal/retainer",
        http: bad_http,
        api_key: "sk_test_123"
      )
    end
  end

  test "process_webhook_event! handles pause, resume, update, cancel idempotently" do
    created = Time.zone.local(2026, 12, 22, 10, 0, 0).to_i

    # 1. Paused (plus duplicate)
    pause_event = {
      "type" => "customer.subscription.paused",
      "created" => created,
      "data" => { "object" => { "id" => "sub_test_001", "customer" => "cus_test_001", "status" => "paused" } }
    }
    assert_difference -> { @plan.retainer_pauses.count }, 1 do
      StripeService.process_webhook_event!(pause_event)
      StripeService.process_webhook_event!(pause_event)
    end
    assert @plan.reload.paused?
    assert_equal "paused", @plan.stripe_status

    # 2. Resumed (plus duplicate, even if webhook timestamp is earlier than paused_on)
    resume_event = {
      "type" => "customer.subscription.resumed",
      "created" => (Time.zone.local(2026, 12, 21, 23, 0, 0)).to_i,
      "data" => { "object" => { "id" => "sub_test_001", "customer" => "cus_test_001", "status" => "active" } }
    }
    StripeService.process_webhook_event!(resume_event)
    StripeService.process_webhook_event!(resume_event)
    assert_not @plan.reload.paused?
    assert_equal "active", @plan.stripe_status
    assert_equal Date.new(2026, 12, 22), @plan.retainer_pauses.first.resumed_on

    # 3. Updated with pause_collection + customer lookup backfill
    @plan.update!(stripe_subscription_id: nil)
    updated_pause = {
      "type" => "customer.subscription.updated",
      "created" => Time.zone.local(2026, 12, 23, 9, 0, 0).to_i,
      "data" => {
        "object" => {
          "id" => "sub_new_999",
          "customer" => "cus_test_001",
          "status" => "active",
          "pause_collection" => { "behavior" => "void" }
        }
      }
    }
    assert_difference -> { @plan.retainer_pauses.count }, 1 do
      StripeService.process_webhook_event!(updated_pause)
    end
    assert @plan.reload.paused?
    assert_equal "sub_new_999", @plan.stripe_subscription_id

    # 4. Deleted triggers give_notice! idempotently
    deleted_event = {
      "type" => "customer.subscription.deleted",
      "created" => Time.zone.local(2026, 12, 24, 9, 0, 0).to_i,
      "data" => { "object" => { "id" => "sub_new_999", "customer" => "cus_test_001", "status" => "canceled" } }
    }
    StripeService.process_webhook_event!(deleted_event)
    assert @plan.reload.notice_given?
    assert_equal Date.new(2026, 12, 24), @plan.notice_given_on
    assert_equal "canceled", @plan.stripe_status
    assert @plan.handover_items.any?

    later_deleted = deleted_event.merge("created" => Time.zone.local(2026, 12, 29, 9, 0, 0).to_i)
    StripeService.process_webhook_event!(later_deleted)
    assert_equal Date.new(2026, 12, 24), @plan.reload.notice_given_on
  end

  test "process_webhook_event! ignores unknown events and respects yearly pause limit gracefully" do
    res = StripeService.process_webhook_event!({ "type" => "invoice.paid", "data" => { "object" => {} } })
    assert_equal false, res[:handled]

    2.times do |i|
      @plan.pause!(on: Date.new(2026, i + 1, 1))
      @plan.resume!(on: Date.new(2026, i + 1, 10))
    end

    assert_no_difference -> { @plan.retainer_pauses.count } do
      StripeService.process_webhook_event!(
        "type" => "customer.subscription.paused",
        "created" => Time.zone.local(2026, 12, 22, 10, 0, 0).to_i,
        "data" => { "object" => { "id" => "sub_test_001", "customer" => "cus_test_001", "status" => "paused" } }
      )
    end
    assert_not @plan.reload.paused?
    assert_equal "paused", @plan.stripe_status
  end
end
