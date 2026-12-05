class UatRound < ApplicationRecord
  class NotAllowed < StandardError; end

  belongs_to :project
  has_many :test_results, -> { joins(:test_case).order("test_cases.code") }, dependent: :destroy
  has_one :sign_off, dependent: :restrict_with_error

  # open = 客測緊；changes_requested = 客交咗有問題要改；signed_off = 已簽，鎖死
  enum :status, { open: 0, changes_requested: 1, signed_off: 2 }, prefix: :status

  # 同一個狀態，你（admin）同客睇到嘅講法唔同
  STATUS_LABELS = {
    admin: { "open" => "客戶測試中", "changes_requested" => "要修正", "signed_off" => "已簽署" },
    client: { "open" => "測試中", "changes_requested" => "等 IT 修正", "signed_off" => "已簽署" }
  }.freeze

  validates :number, presence: true, uniqueness: { scope: :project_id }

  def status_label(audience = :admin) = STATUS_LABELS.fetch(audience).fetch(status)

  def all_answered? = test_results.none?(&:status_pending?)
  def all_passed? = test_results.any? && test_results.all?(&:status_pass?)
  def failing_results = test_results.reject(&:status_pass?)
  # 客報咗 Fail／測唔到，IT 未回覆
  def unanswered_problems = test_results.select(&:needs_fix?)

  def counts
    TestResult.statuses.keys.index_with { |s| test_results.count { |r| r.status == s } }
  end

  # 客交結果但有問題：關 round，等你改完開下一個
  def request_changes!
    raise NotAllowed, "呢個 round 已經關咗" unless status_open?
    raise NotAllowed, "仲有 test case 未剔" unless all_answered?
    raise NotAllowed, "全部 pass 嘅話請直接 sign-off" if all_passed?

    update!(status: :changes_requested, closed_at: Time.current)
  end
end
