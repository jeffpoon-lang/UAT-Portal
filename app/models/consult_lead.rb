# 見面前置問卷提交紀錄：公開 /consult 頁收料，Admin 喺 /admin/leads 跟進及一鍵轉為正式客戶
class ConsultLead < ApplicationRecord
  belongs_to :converted_client, class_name: "Client", optional: true

  enum :status, {
    new_lead: 0,
    zoom1_booked: 1,
    zoom2_demo: 2,
    won: 3,
    declined: 4
  }, prefix: :status

  STATUS_LABELS = {
    "new_lead" => "新填表",
    "zoom1_booked" => "已約傾偈",
    "zoom2_demo" => "Demo 跟進中",
    "won" => "已成交",
    "declined" => "暫不適合"
  }.freeze

  TEAM_SIZES = [
    "得我一個人",
    "2–5 人",
    "6–15 人",
    "15 人以上"
  ].freeze

  BOTTLENECK_OPTIONS = [
    "想開線上課程，但卡喺上架、銷售頁、收款或者自動跟進",
    "想整一個自家 AI 助教／知識庫，幫學生或客人答重複問題（香港免 VPN）",
    "想有個似樣嘅官方網站、服務介紹頁或者活動報名流程",
    "拍片、剪片、上字幕或者整理自媒體內容太嘥時間",
    "報價單、整理資料、或者唔同工具之間成日要人手抄嚟抄去"
  ].freeze

  WEEKLY_HOURS_OPTIONS = [
    "5 小時以下",
    "5–10 小時",
    "10–20 小時",
    "20 小時以上"
  ].freeze

  TOOL_OPTIONS = [
    "WhatsApp（個人版）",
    "WhatsApp Business",
    "Instagram",
    "Facebook",
    "Google Workspace（Gmail / Sheets / Drive）",
    "Excel / Outlook",
    "Notion / Airtable",
    "網站或開課平台（Systeme.io / Shopify 等）"
  ].freeze

  AI_TOOL_OPTIONS = [
    "ChatGPT",
    "Gemini",
    "Claude",
    "Poe / Perplexity / 其他",
    "暫時未點用過"
  ].freeze

  AI_PAID_OPTIONS = [
    "只係用免費版",
    "有付費訂閱",
    "暫時未用開"
  ].freeze

  TIMELINE_OPTIONS = [
    "越快越好（今個月內）",
    "未來 1–2 個月",
    "先交流了解，未有急切時間表"
  ].freeze

  GOAL_OPTIONS = [
    "先交流了解，睇下 AI 幫到自己啲乜",
    "想先解決 1 個最嘥時間嘅流程",
    "想砌好自己嘅網站／平台／系統",
    "想搵人長期幫手跟進同優化"
  ].freeze

  normalizes :email, with: ->(e) { e.strip.downcase }
  normalizes :name, :company_or_role, :whatsapp, with: ->(s) { s.strip }
  normalizes :instagram, with: ->(h) {
    cleaned = h.strip.sub(%r{\Ahttps?://(www\.)?instagram\.com/}i, "").split(/[\/?]/).first.to_s.delete_prefix("@").strip
    cleaned.present? ? "@#{cleaned}" : ""
  }

  scope :recent, -> { order(created_at: :desc) }
  scope :open_inbox, -> { where(status: [ :new_lead, :zoom1_booked, :zoom2_demo ]) }

  validates :name, presence: { message: "請填稱呼" }
  validates :company_or_role, presence: { message: "請填你做緊邊行或者角色" }
  validates :top_bottleneck, presence: { message: "請至少揀或者寫低一樣想處理嘅事" }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, message: "Email 格式唔太啱" }, allow_blank: true
  validate :contact_method_present

  def status_label = STATUS_LABELS.fetch(status)

  def contact_summary
    [ whatsapp.presence, instagram.presence, email.presence ].compact.join(" · ")
  end

  def instagram_handle
    handle = instagram.to_s.delete_prefix("@")
    handle if handle.match?(/\A[A-Za-z0-9._]{1,30}\z/)
  end

  def converted? = converted_client_id.present?

  # 一鍵轉為正式 Client（冪等：已經轉過就直接回傳同一個 client）
  def convert_to_client!(code: nil)
    return converted_client if converted?

    transaction do
      client = Client.create!(
        name: company_or_role.presence || name,
        code: code.presence || generate_client_code,
        contact_email: email.presence
      )
      update!(converted_client: client, status: :won)
      client
    end
  end

  private
    def contact_method_present
      return if email.present? || whatsapp.present?

      errors.add(:whatsapp, "WhatsApp 同 Email 請至少填一個，方便聯絡你")
    end

    def generate_client_code
      base = "#{company_or_role} #{name}".upcase.gsub(/[^A-Z0-9]/, "")[0, 8]
      base = "LD#{id.to_s.last(8)}" if base.length < 2

      candidate = base
      suffix = 2
      while Client.exists?(code: candidate)
        suffix_str = suffix.to_s
        candidate = "#{base[0, 12 - suffix_str.length]}#{suffix_str}"
        suffix += 1
      end
      candidate
    end
end
