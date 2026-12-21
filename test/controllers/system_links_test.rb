require "test_helper"

# 系統資料頁：admin 記低網址同帳戶，客戶喺 portal 睇
class SystemLinksTest < ActionDispatch::IntegrationTest
  setup do
    @project = projects(:yoga_course)
    @project.update!(phase: :maintenance)
  end

  test "admin adds a link and support notes, and the client sees them" do
    sign_in_as users(:one)
    get new_admin_project_system_link_path(@project, kind: "admin")
    assert_response :success
    assert_select "select#system_link_kind option[selected][value=admin]"

    post admin_project_system_links_path(@project), params: { system_link: {
      kind: "admin", label: "報名 Admin", url: "https://admin.demoyoga.example/login",
      account_owner: "Demo Yoga（hello@demoyoga.example）", note: "連續 5 次錯密碼會鎖 15 分鐘" } }
    assert_redirected_to admin_project_path(@project, anchor: "system-links")
    patch admin_project_path(@project), params: { project: { support_notes: "緊急：WhatsApp 5123 4567" } }

    get admin_project_path(@project)
    assert_select "#system-links", text: /報名 Admin/
    sign_out

    sign_in_as users(:two)
    get portal_project_path(@project)
    assert_select "a[href=?]", portal_project_system_path(@project), text: /系統資料/

    get portal_project_system_path(@project)
    assert_response :success
    assert_select "h2", text: /管理後台/
    assert_select "a[href='https://admin.demoyoga.example/login'][target=_blank][rel~=noopener]", text: /報名 Admin/
    assert_match "Demo Yoga（hello@demoyoga.example）", response.body
    assert_match "連續 5 次錯密碼會鎖 15 分鐘", response.body
    assert_match "緊急：WhatsApp 5123 4567", response.body
  end

  test "only web addresses are allowed" do
    sign_in_as users(:one)
    assert_no_difference -> { SystemLink.count } do
      post admin_project_system_links_path(@project), params: { system_link: { kind: "site", label: "壞連結", url: "javascript:alert(1)" } }
    end
    assert_response :unprocessable_entity
    assert_select ".field-error", text: /要係 http:\/\/ 或者 https:\/\/ 開頭嘅網址/
  end

  test "admin edits and deletes a link" do
    link = @project.system_links.create!(kind: "site", label: "官網", url: "https://demoyoga.example")
    sign_in_as users(:one)
    get edit_admin_project_system_link_path(@project, link)
    assert_response :success
    patch admin_project_system_link_path(@project, link), params: { system_link: { label: "官方網站" } }
    assert_equal "官方網站", link.reload.label
    delete admin_project_system_link_path(@project, link)
    assert_not SystemLink.exists?(link.id)
  end

  test "an empty system page says so, and other clients can't open it" do
    sign_in_as users(:two)
    get portal_project_system_path(@project)
    assert_response :success
    assert_select ".empty", text: /未有系統資料/

    get portal_systems_path
    assert_response :success
    assert_select ".empty", text: /未有系統資料/
    sign_out

    sign_in_as users(:other_client)
    get portal_project_system_path(@project)
    assert_response :not_found
  end

  test "admin updates health status and batch marks all systems healthy" do
    site = @project.system_links.create!(kind: "site", label: "官網", url: "https://demoyoga.example")
    api = @project.system_links.create!(kind: "service", label: "自動化流程", health_status: :down, uptime_note: "API 超時")

    sign_in_as users(:one)
    patch admin_project_system_link_path(@project, site), params: {
      system_link: { health_status: "degraded", uptime_note: "回應稍慢，跟進中" }
    }
    assert_redirected_to admin_project_path(@project, anchor: "system-links")
    assert site.reload.degraded?
    assert_equal "回應稍慢，跟進中", site.uptime_note
    assert_not_nil site.last_checked_at

    get admin_project_path(@project)
    assert_select "#system-links button", text: /全部標記今日正常/

    post mark_all_healthy_admin_project_system_links_path(@project)
    assert_redirected_to admin_project_path(@project, anchor: "system-links")
    assert site.reload.healthy?
    assert api.reload.healthy?
    assert_not_nil api.last_checked_at
  end

  test "client cannot batch mark systems healthy" do
    sign_in_as users(:two)
    post mark_all_healthy_admin_project_system_links_path(@project)
    assert_response :forbidden
  end

  test "portal systems index, project system page, and client home display health lights, checked time, and notes" do
    checked_at = Time.zone.local(2026, 12, 20, 8, 15, 0)
    @project.system_links.create!(kind: "site", label: "主站", health_status: :healthy, last_checked_at: checked_at, uptime_note: "一切正常")
    @project.system_links.create!(kind: "admin", label: "管理頁", health_status: :degraded, last_checked_at: checked_at, uptime_note: "圖片上傳偏慢")
    @project.system_links.create!(kind: "service", label: "付款網關", health_status: :down, last_checked_at: checked_at, uptime_note: "暫時斷線")
    @project.system_links.create!(kind: "doc", label: "知識庫", health_status: :maintenance, last_checked_at: checked_at, uptime_note: "例行更新中")
    projects(:music_app).system_links.create!(kind: "site", label: "其他客網站", health_status: :down, uptime_note: "唔應該睇到")

    sign_in_as users(:two)

    [ portal_projects_path, portal_project_path(@project), portal_systems_path, portal_project_system_path(@project) ].each do |path|
      get path
      assert_response :success, path
      assert_select ".badge-success .bg-emerald-500", minimum: 1
      assert_select ".badge-warning .bg-amber-500", minimum: 1
      assert_select ".badge-danger .bg-red-500", minimum: 1
      assert_select ".badge-info .bg-sky-500", minimum: 1
      assert_match "正常運作", response.body
      assert_match "部分異常／偏慢", response.body
      assert_match "暫停／斷線", response.body
      assert_match "維護中", response.body
      assert_match "上次巡檢：", response.body
      assert_match "一切正常", response.body
      assert_match "圖片上傳偏慢", response.body
      assert_match "暫時斷線", response.body
      assert_match "例行更新中", response.body
      assert_no_match "其他客網站", response.body
      assert_no_match "唔應該睇到", response.body
    end
  end
end
