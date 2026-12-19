# Maintenance ticket：上線後客戶報問題、要求小改動，或專屬月費方案排隊任務
class Ticket < ApplicationRecord
  belongs_to :project
  belongs_to :opened_by, class_name: "User"
  has_many :logs, -> { order(:logged_on, :created_at) }, class_name: "TicketLog", dependent: :destroy
  has_many_attached :screenshots

  enum :priority, { low: 0, normal: 1, urgent: 2 }, prefix: :priority
  enum :status, { open: 0, in_progress: 1, waiting_client: 2, resolved: 3 }, prefix: :status
  # 修改：計入 retainer 每月輪數（或排隊制進行中上限）；系統故障：唔計亦不受限
  enum :kind, { change: 0, fault: 1 }, prefix: :kind

  PRIORITY_LABELS = { "low" => "唔急", "normal" => "一般", "urgent" => "緊急" }.freeze
  STATUS_LABELS = { "open" => "未處理", "in_progress" => "處理中", "waiting_client" => "等客戶回覆", "resolved" => "已解決" }.freeze
  KIND_LABELS = { "change" => "修改", "fault" => "系統故障" }.freeze
  OPEN_PHASES = %w[launch maintenance].freeze

  # 客戶喺表格剔「明白要另收費」，唔存落 DB
  attribute :confirm_extra_round, :boolean, default: false

  normalizes :loom_url, with: ->(url) { url.strip.presence }

  scope :unresolved, -> { where.not(status: :resolved) }
  scope :ordered_queue, -> { reorder(Arel.sql("COALESCE(tickets.queue_position, 2147483647) ASC, tickets.created_at ASC, tickets.id ASC")) }

  before_validation :assign_doc_number, on: :create
  before_validation :assign_extra_round, on: :create
  before_validation :assign_queue_position, on: :create
  before_save :clear_extra_round, if: -> { will_save_change_to_kind? && kind_fault? }
  before_save :track_resolved_at, if: :will_save_change_to_status?

  validates :doc_number, presence: true, uniqueness: true
  validates :title, :body, presence: true
  validates :estimated_days, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 30 }
  validate :project_accepts_tickets, on: :create
  validate :extra_round_confirmed, on: :create
  validate :loom_url_is_https
  validate :buffet_wip_and_pause_guard
  validate :screenshots_are_images

  def priority_label = PRIORITY_LABELS.fetch(priority)
  def kind_label = KIND_LABELS.fetch(kind)
  def retainer_plan = project&.client&.retainer_plan
  def status_label = STATUS_LABELS.fetch(status)
  # 只計已儲存嘅記錄（admin 頁會 build 一條未儲存嘅做表格預設值）
  def total_minutes = logs.reject(&:new_record?).sum(&:minutes)

  def acceptance_criteria_lines
    acceptance_criteria.to_s.lines.filter_map { |line| line.strip.sub(/\A[-•*]\s*/, "").presence }
  end

  # 喺同一客戶嘅「排隊中（open）」任務入面上下調優次
  def reorder_in_queue!(direction)
    return false unless status_open? && %w[up down].include?(direction.to_s)

    transaction do
      queue = project.client.tickets.status_open.ordered_queue.to_a
      idx = queue.index { |t| t.id == id }
      return false unless idx

      target_idx = direction.to_s == "up" ? idx - 1 : idx + 1
      return false if target_idx.negative? || target_idx >= queue.size

      queue[idx], queue[target_idx] = queue[target_idx], queue[idx]
      queue.each_with_index do |ticket, i|
        ticket.update_column(:queue_position, i + 1)
      end
    end
    reload
    true
  end

  private
    def assign_doc_number
      return if doc_number.present? || project.nil?

      n = Ticket.joins(:project).where(projects: { client_id: project.client_id }).count + 1
      self.doc_number = format("TKT-%s-%03d", project.client.code, n)
    end

    def assign_queue_position
      return if queue_position.present? || project.nil?

      max_pos = Ticket.joins(:project)
                      .where(projects: { client_id: project.client_id })
                      .status_open
                      .maximum(:queue_position)
      self.queue_position = (max_pos || 0) + 1
    end

    # 本月已用晒包嘅輪數：呢張修改會計做額外一輪，要客戶事先確認
    def assign_extra_round
      plan = retainer_plan
      return unless kind_change? && plan&.next_round_is_extra?

      self.extra_round = true
      self.extra_round_confirmed_at = Time.current if confirm_extra_round
    end

    def extra_round_confirmed
      return unless extra_round && extra_round_confirmed_at.nil?

      plan = retainer_plan
      errors.add(:base, "本月已用晒 #{plan.included_rounds} 輪修改，再開一張要另收 HK$#{plan.extra_round_hkd}，請剔選確認")
    end

    def loom_url_is_https
      return if loom_url.blank?
      return if loom_url.match?(%r{\Ahttps://[^\s]+\z})

      errors.add(:loom_url, "必須係 https:// 開頭嘅有效連結")
    end

    # 專屬月費（排隊制）硬性保護：暫停中唔可開始新修改任務；進行中修改任務唔可以超過上限（系統故障不受限）
    def buffet_wip_and_pause_guard
      plan = retainer_plan
      return unless plan&.buffet? && kind_change? && status_in_progress?
      return unless new_record? || will_save_change_to_status? || will_save_change_to_kind?

      if plan.paused?
        errors.add(:status, "訂閱目前暫停中，恢復訂閱後先可以將修改任務轉為處理中")
        return
      end

      active_others = plan.active_in_progress_change_tickets.where.not(id: id).count
      if active_others >= plan.max_active_tickets
        errors.add(:status, "目前已有 #{plan.max_active_tickets} 個進行中任務，完成或轉為等客戶回覆後先可以開始下一個")
      end
    end

    # Admin 改做系統故障：唔計輪，亦唔收額外費用
    def clear_extra_round
      self.extra_round = false
      self.extra_round_confirmed_at = nil
    end

    def track_resolved_at
      self.resolved_at = status_resolved? ? (resolved_at || Time.current) : nil
    end

    def project_accepts_tickets
      return if project.nil? || OPEN_PHASES.include?(project.phase)

      errors.add(:base, "Project 上線之後先可以開 maintenance ticket")
    end

    def screenshots_are_images
      screenshots.each do |s|
        errors.add(:screenshots, "只可以上載圖片") unless s.content_type.to_s.start_with?("image/")
        errors.add(:screenshots, "每張唔可以大過 10MB") if s.byte_size.to_i > 10.megabytes
      end
    end
end
