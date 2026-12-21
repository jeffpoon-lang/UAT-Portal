require "test_helper"

class RetainerPortalTest < ActionDispatch::IntegrationTest
  setup do
    @client = clients(:yoga)
    @project = projects(:yoga_course)
    @project.update!(phase: :maintenance)
  end

  def ticket_params(**extra)
    { ticket: { title: "改標題", body: "主頁標題換字", priority: "normal", kind: "change" }.merge(extra) }
  end

  test "admin sets up a retainer and the client uses up the rounds" do
    sign_in_as users(:one)
    get new_admin_client_retainer_plan_path(@client)
    assert_response :success
    post admin_client_retainer_plan_path(@client), params: { retainer_plan: {
      monthly_fee_hkd: 2600, included_rounds: 3, extra_round_hkd: 500,
      starts_on: Date.current.beginning_of_month, notice_days: 30, quote_ref: "QUO-DEMO-006" } }
    assert_redirected_to admin_client_path(@client)
    plan = @client.reload.retainer_plan
    assert_equal 2600, plan.monthly_fee_hkd
    sign_out

    sign_in_as users(:two)
    3.times { post portal_project_tickets_path(@project), params: ticket_params }
    get portal_project_path(@project)
    assert_select "[role=progressbar][aria-valuenow='3'][aria-valuemax='3']"

    get new_portal_project_ticket_path(@project)
    assert_match "我明白，確認開額外一輪", response.body

    assert_no_difference -> { Ticket.count } do
      post portal_project_tickets_path(@project), params: ticket_params
    end
    assert_response :unprocessable_entity
    assert_match "另收 HK$500", response.body

    post portal_project_tickets_path(@project), params: ticket_params(confirm_extra_round: "1")
    assert Ticket.last.extra_round?

    post portal_project_tickets_path(@project), params: ticket_params(kind: "fault", title: "付款頁 500 error")
    assert_not Ticket.last.extra_round?
    sign_out

    sign_in_as users(:one)
    get admin_maintenance_report_path(client_id: @client.id, month: Date.current.strftime("%Y-%m"))
    assert_match "用咗 4 輪", response.body
    assert_match "HK$3,100", response.body

    post admin_monthly_updates_path, params: { monthly_update: {
      client_id: @client.id, month: Date.current.strftime("%Y-%m"), done_summary: "主頁改咗四次", next_steps: "下月加 FAQ" } }
    follow_redirect!
    assert_match "主頁改咗四次", response.body
    assert_match "下月加 FAQ", response.body

    get admin_retention_path
    assert_response :success
    assert_match @client.name, response.body
    assert_match "4／3", response.body
  end

  test "notice of termination lists a handover each side can tick" do
    plan = @client.create_retainer_plan!(monthly_fee_hkd: 2600, starts_on: Date.current.beginning_of_month)

    sign_in_as users(:one)
    post give_notice_admin_client_retainer_plan_path(@client), params: { notice_given_by: "client", notice_given_on: "2026-11-20" }
    assert_redirected_to admin_client_path(@client)
    assert_equal Date.new(2026, 12, 20), plan.reload.ends_on
    get admin_client_path(@client)
    assert_match "2026-12-20", response.body
    sign_out

    client_item = plan.handover_items.detect(&:side_client?)
    provider_item = plan.handover_items.detect(&:side_provider?)

    sign_in_as users(:two)
    get portal_retainer_path
    assert_response :success
    assert_match client_item.title, response.body

    patch portal_handover_item_path(client_item), params: { done: "1" }
    assert_redirected_to portal_retainer_path
    assert client_item.reload.done?

    patch portal_handover_item_path(provider_item), params: { done: "1" }
    assert_response :forbidden
    assert_not provider_item.reload.done?
    sign_out

    sign_in_as users(:other_client)
    patch portal_handover_item_path(client_item), params: { done: "0" }
    assert_response :not_found
    assert client_item.reload.done?
    sign_out

    sign_in_as users(:one)
    patch admin_handover_item_path(provider_item), params: { done: "1" }
    assert provider_item.reload.done?
    post withdraw_notice_admin_client_retainer_plan_path(@client)
    assert_nil plan.reload.notice_given_on
  end

  test "admin can reclassify a ticket as a fault" do
    @client.create_retainer_plan!(monthly_fee_hkd: 2600, included_rounds: 0, starts_on: Date.current.beginning_of_month)
    ticket = @project.tickets.create!(opened_by: users(:two), title: "x", body: "y", confirm_extra_round: true)
    assert ticket.extra_round?

    sign_in_as users(:one)
    patch admin_ticket_path(ticket), params: { ticket: { kind: "fault" } }
    assert ticket.reload.kind_fault?
    assert_not ticket.extra_round?
  end

  test "clients cannot reach retainer admin pages" do
    sign_in_as users(:two)
    get admin_retention_path
    assert_response :forbidden
    get new_admin_client_retainer_plan_path(@client)
    assert_response :forbidden
    post admin_monthly_updates_path, params: { monthly_update: { client_id: @client.id, month: "2026-11" } }
    assert_response :forbidden
  end

  test "client without a retainer is sent back from the retainer page" do
    sign_in_as users(:two)
    get portal_retainer_path
    assert_redirected_to portal_projects_path
  end

  test "admin configures a buffet plan, pauses and resumes it, and client sees status" do
    sign_in_as users(:one)
    post admin_client_retainer_plan_path(@client), params: { retainer_plan: {
      plan_mode: "buffet", max_active_tickets: 1, monthly_fee_hkd: 9800,
      included_rounds: 0, extra_round_hkd: 0, starts_on: Date.current.beginning_of_month, notice_days: 30
    } }
    assert_redirected_to admin_client_path(@client)
    plan = @client.reload.retainer_plan
    assert plan.buffet?

    post pause_admin_client_retainer_plan_path(@client), params: { paused_on: Date.current.iso8601, reason: "去旅行" }
    assert_redirected_to admin_client_path(@client)
    assert plan.reload.paused?
    sign_out

    sign_in_as users(:two)
    get portal_retainer_path
    assert_response :success
    assert_match "專屬月費方案", response.body
    assert_match "暫停中", response.body
    assert_match "去旅行", response.body

    post pause_admin_client_retainer_plan_path(@client)
    assert_response :forbidden
    post resume_admin_client_retainer_plan_path(@client)
    assert_response :forbidden
    sign_out

    sign_in_as users(:one)
    post resume_admin_client_retainer_plan_path(@client), params: { resumed_on: Date.current.iso8601 }
    assert_redirected_to admin_client_path(@client)
    assert_not plan.reload.paused?
  end

  test "admin pause and resume handle invalid dates, limit errors, and buffet edit" do
    plan = @client.create_retainer_plan!(monthly_fee_hkd: 2600, included_rounds: 3, extra_round_hkd: 500,
                                         starts_on: Date.new(2026, 1, 1), notice_days: 30)

    sign_in_as users(:one)
    patch admin_client_retainer_plan_path(@client), params: { retainer_plan: {
      plan_mode: "buffet", max_active_tickets: 2, monthly_fee_hkd: 9800,
      included_rounds: 0, extra_round_hkd: 0, starts_on: "2026-01-01", notice_days: 30
    } }
    assert_redirected_to admin_client_path(@client)
    assert plan.reload.buffet?
    assert_equal 2, plan.max_active_tickets

    post pause_admin_client_retainer_plan_path(@client), params: { paused_on: "not-a-date" }
    assert_redirected_to admin_client_path(@client)
    assert_equal "日期格式唔啱", flash[:alert]

    post resume_admin_client_retainer_plan_path(@client), params: { resumed_on: "2026-02-01" }
    assert_redirected_to admin_client_path(@client)
    assert_equal "訂閱目前未有暫停", flash[:alert]

    post pause_admin_client_retainer_plan_path(@client), params: { paused_on: "2026-02-10" }
    post resume_admin_client_retainer_plan_path(@client), params: { resumed_on: "bad-date" }
    assert_equal "日期格式唔啱", flash[:alert]

    post resume_admin_client_retainer_plan_path(@client), params: { resumed_on: "2026-02-01" }
    assert_match "唔可以早過暫停日期", flash[:alert]

    post resume_admin_client_retainer_plan_path(@client), params: { resumed_on: "2026-02-20" }
    post pause_admin_client_retainer_plan_path(@client), params: { paused_on: "2026-04-01" }
    post resume_admin_client_retainer_plan_path(@client), params: { resumed_on: "2026-04-15" }
    post pause_admin_client_retainer_plan_path(@client), params: { paused_on: "2026-06-01" }
    assert_match "今年已達暫停上限", flash[:alert]
    assert_not plan.reload.paused?
  end

  test "portal billing portal button respects graceful degradation and redirects when configured" do
    plan = @client.create_retainer_plan!(
      plan_mode: :buffet, monthly_fee_hkd: 9800, included_rounds: 0, extra_round_hkd: 0,
      starts_on: Date.current.beginning_of_month, notice_days: 30,
      stripe_customer_id: "cus_portal_001", stripe_subscription_id: "sub_portal_001", stripe_status: "active"
    )

    sign_in_as users(:two)

    # Without STRIPE_SECRET_KEY: page works normally, button hidden, POST shows friendly alert
    with_env("STRIPE_SECRET_KEY" => nil) do
      get portal_retainer_path
      assert_response :success
      assert_no_match "管理訂閱／換卡／暫停", response.body
      assert_match "訂閱正常", response.body

      post billing_portal_portal_retainer_path
      assert_redirected_to portal_retainer_path
      assert_equal "未啟用網上訂閱管理", flash[:alert]
    end

    # With STRIPE_SECRET_KEY but no stripe_customer_id: button hidden
    plan.update!(stripe_customer_id: nil)
    with_env("STRIPE_SECRET_KEY" => "sk_test_123") do
      get portal_retainer_path
      assert_response :success
      assert_no_match "管理訂閱／換卡／暫停", response.body
    end

    # With both configured: button shown and redirects to Stripe Billing Portal URL
    plan.update!(stripe_customer_id: "cus_portal_001")
    with_env("STRIPE_SECRET_KEY" => "sk_test_123") do
      get portal_retainer_path
      assert_response :success
      assert_match "管理訂閱／換卡／暫停", response.body

      with_stubbed_method(StripeService, :create_billing_portal_session, ->(**) { "https://billing.stripe.com/p/session/test_999" }) do
        post billing_portal_portal_retainer_path
        assert_redirected_to "https://billing.stripe.com/p/session/test_999"
      end

      with_stubbed_method(StripeService, :create_billing_portal_session, ->(**) { raise StripeService::Error, "Stripe timeout" }) do
        post billing_portal_portal_retainer_path
        assert_redirected_to portal_retainer_path
        assert_match "Stripe timeout", flash[:alert]
      end
    end
  end

  test "admin can save optional Stripe customer and subscription IDs on retainer plan" do
    sign_in_as users(:one)
    post admin_client_retainer_plan_path(@client), params: { retainer_plan: {
      plan_mode: "buffet", max_active_tickets: 1, monthly_fee_hkd: 9800,
      included_rounds: 0, extra_round_hkd: 0, starts_on: Date.current.beginning_of_month, notice_days: 30,
      stripe_customer_id: " cus_admin_1 ", stripe_subscription_id: " sub_admin_1 "
    } }
    assert_redirected_to admin_client_path(@client)

    plan = @client.reload.retainer_plan
    assert_equal "cus_admin_1", plan.stripe_customer_id
    assert_equal "sub_admin_1", plan.stripe_subscription_id

    get admin_client_path(@client)
    assert_response :success
    assert_match "cus_admin_1", response.body
    assert_match "sub_admin_1", response.body
  end

  private
    def with_env(overrides)
      previous = overrides.keys.index_with { |k| ENV[k] }
      overrides.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
      yield
    ensure
      previous.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    end

    def with_stubbed_method(klass, method_name, callable)
      sc = klass.singleton_class
      original = klass.method(method_name)
      sc.define_method(method_name, callable)
      yield
    ensure
      sc.define_method(method_name, original)
    end
end
