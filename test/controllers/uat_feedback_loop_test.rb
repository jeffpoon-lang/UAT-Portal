require "test_helper"

# 客戶要測／內部測、IT 修正回覆、email 通知、簽署後轉做 Maintenance
class UatFeedbackLoopTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper

  setup do
    @project = projects(:yoga_course)
    @checkout = test_cases(:checkout)
    @payment = test_cases(:payment)
  end

  test "internal-only test cases stay out of the client's round" do
    @payment.update!(client_tests: false)
    round = @project.open_next_round!
    assert_equal [ "TC-01" ], round.test_results.map { |r| r.test_case.code }

    sign_in_as users(:two)
    get portal_project_path(@project)
    assert_select "li", text: /TC-02.*IT 內部測試/m
  end

  test "a round cannot open when no case is for the client" do
    @project.test_cases.update_all(client_tests: false)
    assert_equal "未有客戶要測嘅 test case", @project.reload.cannot_open_round_reason
  end

  test "admin marks a case internal-only in the form" do
    sign_in_as users(:one)
    patch admin_project_test_case_path(@project, @payment), params: { test_case: { client_tests: "0" } }
    assert_not @payment.reload.client_tests
    get admin_project_path(@project)
    assert_match "只內部測", response.body
    assert_match "只係 IT 內部測 <span class=\"tabular\">1</span> 條", response.body
  end

  test "a reported problem emails the admin once, and the fix asks the client to test again" do
    round = @project.open_next_round!
    result = round.test_results.detect { |r| r.test_case == @payment }

    sign_in_as users(:two)
    assert_enqueued_email_with UatMailer, :problem_reported, args: [ result ] do
      patch portal_project_uat_round_test_result_path(@project, round, result),
            params: { test_result: { status: "fail", comment: "冇收到 email" } }
    end
    # 再改備註，狀態冇變：唔再寄
    assert_no_enqueued_emails do
      patch portal_project_uat_round_test_result_path(@project, round, result),
            params: { test_result: { status: "fail", comment: "冇收到 email，試咗兩次" } }
    end
    sign_out

    sign_in_as users(:one)
    get admin_root_path
    assert_match "客報咗問題", response.body
    get admin_project_uat_round_path(@project, round)
    assert_match "記低修正，通知客戶", response.body

    assert_enqueued_email_with UatMailer, :fix_recorded, args: [ result ] do
      post admin_project_uat_round_fixes_path(@project, round), params: { test_result_id: result.id, fix_note: "改咗寄 email 嘅設定" }
    end
    result.reload
    assert result.status_pending?, "the client has to test it again"
    assert_equal "改咗寄 email 嘅設定", result.fix_note
    assert_equal "冇收到 email，試咗兩次", result.comment
    get admin_root_path
    assert_no_match "客報咗問題", response.body
    sign_out

    sign_in_as users(:two)
    get portal_project_uat_round_path(@project, round)
    assert_match "IT 已修正", response.body
    assert_match "改咗寄 email 嘅設定", response.body
    assert_match "麻煩再試一次", response.body
  end

  test "a fix written after the round was handed back shows in the next round" do
    round1 = @project.open_next_round!
    round1.test_results.each { |r| r.update!(status: r.test_case == @payment ? :fail : :pass, comment: "冇收到 email") }

    sign_in_as users(:two)
    assert_enqueued_email_with UatMailer, :round_submitted, args: [ round1 ] do
      post request_changes_portal_project_uat_round_path(@project, round1)
    end
    sign_out

    failed = round1.test_results.detect { |r| r.test_case == @payment }
    sign_in_as users(:one)
    post admin_project_uat_round_fixes_path(@project, round1), params: { test_result_id: failed.id, fix_note: "改好 SMTP" }
    assert failed.reload.status_fail?, "a handed-back round stays as the client left it"

    perform_enqueued_jobs do
      post admin_project_uat_rounds_path(@project)
    end
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ "two@example.com" ], mail.to
    assert_match "Round 2 可以開始測試", mail.subject
    assert_match "上一輪報嘅問題已經改咗 1 條", mail.body.encoded
    sign_out

    round2 = @project.uat_rounds.reload.last
    sign_in_as users(:two)
    get portal_project_uat_round_path(@project, round2)
    assert_match "上一輪（Round 1）報咗Fail，IT 已修正", response.body
    assert_match "改好 SMTP", response.body
  end

  test "a fix needs a note and a problem to fix" do
    round = @project.open_next_round!
    passed = round.test_results.first
    passed.update!(status: :pass)
    sign_in_as users(:one)
    post admin_project_uat_round_fixes_path(@project, round), params: { test_result_id: passed.id, fix_note: "x" }
    assert_equal "呢條冇報問題，唔使記修正", flash[:alert]

    passed.update!(status: :fail, comment: "壞咗")
    post admin_project_uat_round_fixes_path(@project, round), params: { test_result_id: passed.id, fix_note: " " }
    assert_equal "請寫低改咗乜", flash[:alert]
  end

  test "sign-off emails the admin, then the project goes live into maintenance" do
    round = @project.open_next_round!
    round.test_results.each { |r| r.update!(status: :pass) }

    sign_in_as users(:one)
    post go_live_admin_project_path(@project)
    assert_equal "UAT 未驗收，未可以轉做 Maintenance", flash[:alert]
    sign_out

    sign_in_as users(:two)
    perform_enqueued_jobs do
      post sign_off_portal_project_uat_round_path(@project, round), params: { signer_name: "Demo Client", confirm: "1" }
    end
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ "one@example.com" ], mail.to
    assert_match "已簽署（UAT-DEMOYOGA-001）", mail.subject

    get portal_project_path(@project)
    assert_select "#next-heading", text: /驗收完成，下一步/
    assert_select "a", text: "UAT-DEMOYOGA-001"
    assert_match "IT 安排正式上線", response.body
    sign_out

    sign_in_as users(:one)
    get admin_project_path(@project)
    assert_match "已正式上線，轉做 Maintenance", response.body
    post go_live_admin_project_path(@project)
    @project.reload
    assert @project.phase_maintenance?
    assert_equal Date.current, @project.maintenance_start_on
    sign_out

    sign_in_as users(:two)
    get portal_project_path(@project)
    assert_match "已正式上線", response.body
  end

  test "no email when the client has no login yet" do
    users(:two).destroy
    round = @project.open_next_round!
    assert_nil UatMailer.round_opened(round).message.to
    assert_emails(0) { UatMailer.round_opened(round).deliver_now }
  end
end
