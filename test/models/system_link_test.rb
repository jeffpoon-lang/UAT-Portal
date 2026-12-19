require "test_helper"

class SystemLinkTest < ActiveSupport::TestCase
  setup do
    @project = projects(:yoga_course)
  end

  test "health_status enum defaults to healthy and maps all four states" do
    assert_equal({ "healthy" => 0, "degraded" => 1, "down" => 2, "maintenance" => 3 }, SystemLink.health_statuses)

    link = @project.system_links.create!(kind: "site", label: "官網")
    assert link.healthy?
    assert_equal "正常運作", link.health_status_label
    assert_nil link.last_checked_at

    link.update!(health_status: :degraded)
    assert link.degraded?
    assert_equal "部分異常／偏慢", link.health_status_label
    assert_not_nil link.last_checked_at

    link.update!(health_status: :down)
    assert link.down?
    assert_equal "暫停／斷線", link.health_status_label

    link.update!(health_status: :maintenance)
    assert link.maintenance?
    assert_equal "維護中", link.health_status_label
  end

  test "normalizes blank uptime_note to nil and preserves explicit last_checked_at" do
    checked_at = Time.zone.local(2026, 12, 19, 10, 30, 0)
    link = @project.system_links.create!(
      kind: "service",
      label: "Cloudflare",
      health_status: :degraded,
      last_checked_at: checked_at,
      uptime_note: "   "
    )
    assert_nil link.uptime_note
    assert_equal checked_at.to_i, link.last_checked_at.to_i
  end

  test "mark_all_systems_healthy! only updates links in that project" do
    other_project = projects(:music_app)
    link_a = @project.system_links.create!(kind: "site", label: "官網", health_status: :down)
    link_b = @project.system_links.create!(kind: "admin", label: "後台", health_status: :maintenance)
    other_link = other_project.system_links.create!(kind: "site", label: "Music", health_status: :down)

    now = Time.zone.local(2026, 12, 20, 9, 0, 0)
    count = @project.mark_all_systems_healthy!(at: now)

    assert_equal 2, count
    assert link_a.reload.healthy?
    assert link_b.reload.healthy?
    assert_equal now.to_i, link_a.last_checked_at.to_i
    assert_equal now.to_i, link_b.last_checked_at.to_i
    assert other_link.reload.down?
  end

  test "worst_system_health_link ranks down over degraded over maintenance over healthy" do
    assert_nil @project.worst_system_health_link

    @project.system_links.create!(kind: "site", label: "A", health_status: :healthy)
    maint = @project.system_links.create!(kind: "admin", label: "B", health_status: :maintenance)
    assert_equal maint, @project.worst_system_health_link

    degraded = @project.system_links.create!(kind: "service", label: "C", health_status: :degraded)
    assert_equal degraded, @project.worst_system_health_link

    down = @project.system_links.create!(kind: "doc", label: "D", health_status: :down)
    assert_equal down, @project.worst_system_health_link
  end
end
