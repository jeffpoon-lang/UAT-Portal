class TestResult < ApplicationRecord
  belongs_to :uat_round
  belongs_to :test_case
  has_many_attached :screenshots

  enum :status, { pending: 0, pass: 1, fail: 2, blocked: 3 }, prefix: :status

  STATUS_LABELS = { "pending" => "未測", "pass" => "Pass", "fail" => "Fail", "blocked" => "測唔到" }.freeze
  MAX_SCREENSHOT_BYTES = 10.megabytes

  # 客改結果先要 round 開住；IT 喺已交回嘅 round 寫修正內容唔受限
  validate :round_still_open, on: :update, if: :client_answer_changing?
  validates :comment, presence: { message: "要寫低咩問題" }, if: -> { status_fail? || status_blocked? }
  validate :screenshots_are_images

  def status_label = STATUS_LABELS.fetch(status)

  def fixed? = fixed_at.present?
  def needs_fix? = (status_fail? || status_blocked?) && !fixed?

  # IT 寫低改咗乜。round 仲開住就將結果放返做「未測」，等客再試；
  # round 已交回（要修正）就只係記低，下一個 round 會顯示畀客睇。
  def record_fix!(note)
    raise UatRound::NotAllowed, "請寫低改咗乜" if note.to_s.strip.empty?
    raise UatRound::NotAllowed, "已簽署嘅 round 唔可以再改" if uat_round.status_signed_off?
    raise UatRound::NotAllowed, "呢條冇報問題，唔使記修正" unless status_fail? || status_blocked? || fixed?

    attrs = { fix_note: note.strip, fixed_at: Time.current }
    attrs[:status] = :pending if uat_round.status_open? && (status_fail? || status_blocked?)
    update!(attrs)
  end

  # 上一個 round 同一條 test case 嘅 IT 修正（下一個 round 顯示畀客睇）
  def previous_fix
    TestResult.joins(:uat_round)
              .where(test_case_id: test_case_id, uat_rounds: { project_id: uat_round.project_id })
              .where("uat_rounds.number < ?", uat_round.number)
              .where.not(fixed_at: nil)
              .order("uat_rounds.number DESC").first
  end

  private
    def client_answer_changing?
      will_save_change_to_status? || will_save_change_to_comment? || attachment_changes.any?
    end

    def round_still_open
      errors.add(:base, "呢個 round 已經關咗，唔可以再改") unless uat_round.status_open?
    end

    def screenshots_are_images
      screenshots.each do |s|
        errors.add(:screenshots, "只可以上載圖片") unless s.content_type.to_s.start_with?("image/")
        errors.add(:screenshots, "每張唔可以大過 10MB") if s.byte_size.to_i > MAX_SCREENSHOT_BYTES
      end
    end
end
