require "test_helper"

class TicketQueueTest < ActiveSupport::TestCase
  setup do
    @client = clients(:yoga)
    @project = projects(:yoga_course)
    @project.update!(phase: :maintenance)
    @user = users(:two)
    @plan = @client.create_retainer_plan!(
      plan_mode: :buffet,
      max_active_tickets: 1,
      monthly_fee_hkd: 18_000,
      included_rounds: 0,
      extra_round_hkd: 0,
      starts_on: Date.current.beginning_of_month
    )
  end

  test "assigns incrementing queue_position to open tickets and supports reordering" do
    t1 = @project.tickets.create!(opened_by: @user, title: "第一項", body: "a")
    t2 = @project.tickets.create!(opened_by: @user, title: "第二項", body: "b")
    t3 = @project.tickets.create!(opened_by: @user, title: "第三項", body: "c")

    assert_equal [ t1.id, t2.id, t3.id ], @client.tickets.status_open.ordered_queue.pluck(:id)

    assert t3.reorder_in_queue!("up")
    assert_equal [ t1.id, t3.id, t2.id ], @client.tickets.status_open.ordered_queue.pluck(:id)

    assert t1.reorder_in_queue!("down")
    assert_equal [ t3.id, t1.id, t2.id ], @client.tickets.status_open.ordered_queue.pluck(:id)

    assert_not t3.reorder_in_queue!("up")
    assert_not t2.reorder_in_queue!("down")
  end

  test "enforces max_active_tickets for buffet change tickets while allowing faults" do
    t1 = @project.tickets.create!(opened_by: @user, title: "流程一", body: "a", kind: :change)
    t2 = @project.tickets.create!(opened_by: @user, title: "流程二", body: "b", kind: :change)
    fault = @project.tickets.create!(opened_by: @user, title: "系統壞咗", body: "c", kind: :fault)

    assert t1.update(status: :in_progress)

    assert_not t2.update(status: :in_progress)
    assert_match "目前已有 1 個進行中任務", t2.errors[:status].to_sentence

    # 系統故障不受 WIP 上限限制
    assert fault.update(status: :in_progress)

    # 第一張轉為等客戶回覆後，第二張就可以開始
    assert t1.update(status: :waiting_client)
    assert t2.update(status: :in_progress)
  end

  test "blocks starting change tickets while buffet plan is paused" do
    t1 = @project.tickets.create!(opened_by: @user, title: "新功能", body: "a", kind: :change)
    fault = @project.tickets.create!(opened_by: @user, title: "緊急修復", body: "b", kind: :fault)

    @plan.pause!(on: Date.current, reason: "年假暫停")

    assert_not t1.update(status: :in_progress)
    assert_match "訂閱目前暫停中", t1.errors[:status].to_sentence

    # 故障修復依然允許處理
    assert fault.update(status: :in_progress)
  end

  test "validates loom_url must be https and estimated_days positive" do
    t = @project.tickets.create!(opened_by: @user, title: "示範", body: "a")

    assert t.update(loom_url: "https://www.loom.com/share/abc123", estimated_days: 3)
    assert_not t.update(loom_url: "http://example.com/video")
    assert_not t.update(loom_url: "javascript:alert(1)")
    assert_not t.update(estimated_days: 0)
  end

  test "parses acceptance_criteria into clean non-blank lines" do
    t = @project.tickets.create!(
      opened_by: @user, title: "驗收", body: "a",
      acceptance_criteria: "- 填表 1 分鐘內入 Sheet\n\n• 客收到確認 Email\nAdmin 收到通知"
    )
    assert_equal [ "填表 1 分鐘內入 Sheet", "客收到確認 Email", "Admin 收到通知" ], t.acceptance_criteria_lines
  end
end
