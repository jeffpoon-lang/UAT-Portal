require "test_helper"

class RetainerQueueBoardTest < ActionDispatch::IntegrationTest
  setup do
    @client = clients(:yoga)
    @project = projects(:yoga_course)
    @project.update!(phase: :maintenance)
    @user = users(:two)
  end

  test "buffet client sees 4-column board, reorders backlog, views Loom, and accepts delivery" do
    plan = @client.create_retainer_plan!(
      plan_mode: :buffet,
      max_active_tickets: 1,
      monthly_fee_hkd: 18_000,
      included_rounds: 0,
      extra_round_hkd: 0,
      starts_on: Date.current.beginning_of_month
    )
    t_open1 = @project.tickets.create!(opened_by: @user, title: "排隊任務一", body: "a")
    t_open2 = @project.tickets.create!(opened_by: @user, title: "排隊任務二", body: "b")
    t_active = @project.tickets.create!(opened_by: @user, title: "開發中任務", body: "c", status: :in_progress, estimated_days: 3)
    t_review = @project.tickets.create!(
      opened_by: @user, title: "等驗收任務", body: "d",
      status: :waiting_client,
      loom_url: "https://www.loom.com/share/demo123",
      acceptance_criteria: "填表即入 Google Sheet\n自動寄確認電郵"
    )
    t_done = @project.tickets.create!(opened_by: @user, title: "已完成任務", body: "e", status: :resolved)

    sign_in_as @user
    get portal_tickets_path
    assert_response :success
    assert_select ".app-tabs [aria-current=page]", text: /排隊看板/
    assert_match "排隊中", response.body
    assert_match "進行中", response.body
    assert_match "待驗收", response.body
    assert_match "已完成", response.body
    assert_match "約 3 個工作天", response.body
    assert_match "填表即入 Google Sheet", response.body
    assert_match "自動寄確認電郵", response.body
    assert_select "a[href='https://www.loom.com/share/demo123']"
    assert_match t_done.title, response.body

    # 客戶上下重排自己的排隊任務
    patch reorder_portal_ticket_path(t_open2), params: { direction: "up" }
    assert_redirected_to portal_tickets_path
    assert_equal [ t_open2.id, t_open1.id ], @client.tickets.status_open.ordered_queue.pluck(:id)

    # 客戶一鍵確認收貨
    post accept_portal_ticket_path(t_review)
    assert_redirected_to portal_tickets_path
    assert t_review.reload.status_resolved?

    # 訂閱暫停時看板顯示暫停橫幅
    plan.pause!(on: Date.current, reason: "農曆新年")
    get portal_tickets_path
    assert_match "訂閱目前暫停中", response.body
    assert_match "農曆新年", response.body
    assert_not_nil t_active
  end

  test "client cannot reorder or accept another client's ticket" do
    @client.create_retainer_plan!(
      plan_mode: :buffet, max_active_tickets: 1, monthly_fee_hkd: 18_000,
      included_rounds: 0, extra_round_hkd: 0, starts_on: Date.current.beginning_of_month
    )
    t_open = @project.tickets.create!(opened_by: @user, title: "秘密任務", body: "a")
    t_review = @project.tickets.create!(opened_by: @user, title: "秘密驗收", body: "b", status: :waiting_client)

    sign_in_as users(:other_client)
    patch reorder_portal_ticket_path(t_open), params: { direction: "up" }
    assert_response :not_found

    post accept_portal_ticket_path(t_review)
    assert_response :not_found
    assert t_review.reload.status_waiting_client?
  end

  test "non-buffet client sees standard list view instead of 4-column board" do
    @project.tickets.create!(opened_by: @user, title: "一般維護", body: "a")

    sign_in_as @user
    get portal_tickets_path
    assert_response :success
    assert_match "一般維護", response.body
    assert_no_match "提交新需求", response.body
  end

  test "admin updates loom_url and estimated_days and sees alert when WIP lock blocks" do
    @client.create_retainer_plan!(
      plan_mode: :buffet, max_active_tickets: 1, monthly_fee_hkd: 18_000,
      included_rounds: 0, extra_round_hkd: 0, starts_on: Date.current.beginning_of_month
    )
    t1 = @project.tickets.create!(opened_by: @user, title: "一號", body: "a", status: :in_progress)
    t2 = @project.tickets.create!(opened_by: @user, title: "二號", body: "b", status: :open)

    sign_in_as users(:one)
    patch admin_ticket_path(t1), params: {
      ticket: {
        status: "in_progress",
        loom_url: "https://www.loom.com/share/test999",
        estimated_days: 4,
        acceptance_criteria: "成功收表\n寄出通知"
      }
    }
    assert_redirected_to admin_ticket_path(t1)
    assert_equal "https://www.loom.com/share/test999", t1.reload.loom_url
    assert_equal 4, t1.estimated_days
    assert_equal [ "成功收表", "寄出通知" ], t1.acceptance_criteria_lines

    patch admin_ticket_path(t2), params: { ticket: { status: "in_progress" } }
    assert_redirected_to admin_ticket_path(t2)
    assert t2.reload.status_open?
  end
end
