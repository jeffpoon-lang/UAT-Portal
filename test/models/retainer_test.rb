require "test_helper"

class RetainerTest < ActiveSupport::TestCase
  setup do
    @client = clients(:yoga)
    @project = projects(:yoga_course)
    @project.update!(phase: :maintenance)
    @client_user = users(:two)
    @plan = @client.create_retainer_plan!(monthly_fee_hkd: 2600, included_rounds: 3, extra_round_hkd: 500,
                                          starts_on: Date.current.beginning_of_month, notice_days: 30)
  end

  def new_ticket(**attrs)
    @project.tickets.create!({ opened_by: @client_user, title: "改文字", body: "改主頁標題" }.merge(attrs))
  end

  test "only change tickets in the month count as rounds" do
    2.times { new_ticket }
    new_ticket(kind: :fault)
    travel_to(1.month.ago) { new_ticket }
    assert_equal 2, @plan.rounds_used(Date.current)
    assert_equal 1, @plan.rounds_left(Date.current)
  end

  test "a change ticket past the included rounds needs the client's confirmation" do
    3.times { new_ticket }
    assert @plan.next_round_is_extra?

    ticket = @project.tickets.build(opened_by: @client_user, title: "第四輪", body: "再改")
    assert_not ticket.valid?
    assert_match "HK$500", ticket.errors.full_messages.to_sentence

    ticket.confirm_extra_round = true
    assert ticket.save
    assert ticket.extra_round?
    assert_not_nil ticket.extra_round_confirmed_at
    assert_equal 1, @plan.extra_rounds(Date.current)
    assert_equal 500, @plan.extra_amount_hkd(Date.current)
    assert_equal 3100, @plan.amount_due_hkd(Date.current)
  end

  test "a fault ticket never needs confirmation" do
    3.times { new_ticket }
    ticket = new_ticket(kind: :fault)
    assert_not ticket.extra_round?
  end

  test "no plan means no rounds rule" do
    @plan.destroy!
    4.times { new_ticket }
    assert Ticket.where(extra_round: true).none?
  end

  test "admin turning an extra round into a fault drops the charge" do
    3.times { new_ticket }
    ticket = new_ticket(confirm_extra_round: true)
    assert ticket.extra_round?

    ticket.update!(kind: :fault)
    assert_not ticket.reload.extra_round?
    assert_nil ticket.extra_round_confirmed_at
    assert_equal 0, @plan.extra_amount_hkd(Date.current)
  end

  test "giving notice sets the end date and lists the handover" do
    @plan.give_notice!(by: :client, on: Date.new(2026, 11, 20))
    assert_equal Date.new(2026, 12, 20), @plan.ends_on
    assert_equal RetainerPlan::DEFAULT_HANDOVER_ITEMS.size, @plan.handover_items.count
    assert @plan.handover_items.any?(&:side_client?)
    assert @plan.handover_items.any?(&:side_provider?)
    assert_not @plan.handover_complete?

    @plan.handover_items.each { |i| i.mark!(done: true, user: users(:one)) }
    assert @plan.reload.handover_complete?

    @plan.withdraw_notice!
    assert_nil @plan.reload.ends_on
    assert @plan.handover_items.empty?
  end

  test "the plan stops being active after the notice period" do
    @plan.give_notice!(by: :provider, on: Date.current)
    assert @plan.active_on?(Date.current + 30)
    assert_not @plan.active_on?(Date.current + 31)
    assert @plan.billable_in?(Date.current + 30)
    assert_not @plan.billable_in?((Date.current + 31).next_month)
  end

  test "clients can only tick their own side of the handover" do
    @plan.give_notice!(by: :client)
    client_item = @plan.handover_items.detect(&:side_client?)
    provider_item = @plan.handover_items.detect(&:side_provider?)

    assert client_item.editable_by?(@client_user)
    assert_not provider_item.editable_by?(@client_user)
    assert_not client_item.editable_by?(users(:other_client))
    assert provider_item.editable_by?(users(:one))
  end

  test "retention signals" do
    row = RetentionRow.new(client: @client, today: Date.current)
    assert_equal :healthy, row.signal
    assert_equal :success, row.signal_tone

    music = clients(:music)
    projects(:music_app).update!(phase: :launch)
    assert_equal :no_plan, RetentionRow.new(client: music).signal

    @plan.update!(starts_on: 90.days.ago.to_date)
    assert_equal :low_usage, RetentionRow.new(client: @client).signal
    new_ticket
    assert_equal :healthy, RetentionRow.new(client: @client).signal

    @plan.give_notice!(by: :client)
    assert_equal :notice, RetentionRow.new(client: @client).signal
    assert_equal :ended, RetentionRow.new(client: @client, today: Date.current + 31).signal
  end

  test "frequent extra rounds suggest an upgrade" do
    @plan.update!(starts_on: 2.months.ago.to_date.beginning_of_month)
    [ 1.month.ago, Time.current ].each do |t|
      travel_to(t) do
        3.times { new_ticket }
        new_ticket(confirm_extra_round: true)
      end
    end
    assert_equal 2, RetentionRow.new(client: @client).months_with_extra
    assert_equal :upsell, RetentionRow.new(client: @client).signal
  end

  test "monthly recurring total only counts active plans" do
    assert_equal 2600, RetentionRow.monthly_recurring_hkd
    @plan.give_notice!(by: :client, on: 40.days.ago.to_date)
    assert_equal 0, RetentionRow.monthly_recurring_hkd
  end

  test "buffet plan never marks extra rounds and tracks in-progress change tickets" do
    assert @plan.rounds?
    assert_equal "按輪數維護（Keep Fresh）", @plan.plan_mode_label

    @plan.update!(plan_mode: :buffet, max_active_tickets: 1, included_rounds: 0,
                  stripe_customer_id: "cus_123", stripe_subscription_id: "sub_123", stripe_status: "active")
    assert_equal "專屬月費方案（排隊制）", @plan.plan_mode_label
    assert_equal "cus_123", @plan.stripe_customer_id
    assert_equal "sub_123", @plan.stripe_subscription_id
    assert_equal "active", @plan.stripe_status

    4.times { new_ticket }
    assert_not @plan.next_round_is_extra?
    assert Ticket.where(extra_round: true).none?

    t1 = new_ticket(status: :in_progress)
    new_ticket(status: :open)
    new_ticket(status: :waiting_client)
    new_ticket(status: :resolved)
    new_ticket(kind: :fault, status: :in_progress)
    assert_equal 1, @plan.active_in_progress_count
    assert_equal [ t1 ], @plan.active_in_progress_change_tickets.to_a
  end

  test "max_active_tickets must be a positive integer" do
    @plan.max_active_tickets = 0
    assert_not @plan.valid?
    assert @plan.errors[:max_active_tickets].any?

    @plan.max_active_tickets = -2
    assert_not @plan.valid?

    @plan.max_active_tickets = 2
    assert @plan.valid?
  end

  test "pause and resume enforce yearly limit and update retention signals" do
    @plan.update!(plan_mode: :buffet, monthly_fee_hkd: 9800, starts_on: Date.new(2026, 1, 1))
    assert_equal 2, @plan.pauses_left_in_year(2026)

    pause = @plan.pause!(on: Date.new(2026, 3, 1), reason: "今個月放假")
    assert @plan.paused?
    assert pause.active?
    assert_equal pause, @plan.current_pause
    assert_equal :paused, RetentionRow.new(client: @client, today: Date.new(2026, 3, 5)).signal
    assert_equal :warning, RetentionRow.new(client: @client, today: Date.new(2026, 3, 5)).signal_tone
    assert_not RetentionRow.new(client: @client, today: Date.new(2026, 3, 5)).low_usage?
    assert_equal 0, RetentionRow.monthly_recurring_hkd(today: Date.new(2026, 3, 5))

    assert_raises(ArgumentError) { @plan.pause!(on: Date.new(2026, 3, 10)) }
    assert_raises(ActiveRecord::RecordInvalid) { @plan.resume!(on: Date.new(2026, 2, 28)) }

    @plan.resume!(on: Date.new(2026, 4, 1))
    assert_not @plan.paused?
    assert_not pause.reload.active?
    assert_equal 1, @plan.pauses_left_in_year(2026)
    assert_equal 9800, RetentionRow.monthly_recurring_hkd(today: Date.new(2026, 4, 2))

    second = @plan.pause!(on: Date.new(2026, 6, 1), reason: "   ")
    assert_nil second.reason
    @plan.resume!(on: Date.new(2026, 6, 1))
    assert_equal 0, @plan.pauses_left_in_year(2026)
    assert_raises(ArgumentError) { @plan.pause!(on: Date.new(2026, 9, 1)) }
    assert_raises(ArgumentError) { @plan.resume!(on: Date.new(2026, 9, 2)) }

    next_year_pause = @plan.pause!(on: Date.new(2027, 1, 15), reason: "新一年額度")
    assert next_year_pause.active?
    assert_equal 1, @plan.pauses_left_in_year(2027)
  end

  test "retainer pause validations and retention signal priority" do
    invalid_pause = RetainerPause.new(retainer_plan: @plan, paused_on: nil)
    assert_not invalid_pause.valid?
    assert invalid_pause.errors[:paused_on].any?

    backwards_pause = RetainerPause.new(retainer_plan: @plan, paused_on: Date.new(2026, 5, 10), resumed_on: Date.new(2026, 5, 9))
    assert_not backwards_pause.valid?
    assert_includes backwards_pause.errors[:resumed_on], "唔可以早過暫停日期"

    @plan.pause!(on: Date.new(2026, 5, 1))
    @plan.give_notice!(by: :client, on: Date.new(2026, 5, 2))
    assert_equal :notice, RetentionRow.new(client: @client, today: Date.new(2026, 5, 10)).signal
    assert_equal :ended, RetentionRow.new(client: @client, today: Date.new(2026, 6, 10)).signal
  end
end
