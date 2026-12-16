# 供 sitesquirrels.com/consult 嘅 Cloudflare Worker 轉發問卷回覆入庫
class Api::ConsultLeadsController < ApplicationController
  allow_unauthenticated_access
  skip_forgery_protection
  rate_limit to: 30, within: 1.minute, only: :create,
             with: -> { render json: { ok: false, error: "提交得太密，請稍後再試" }, status: :too_many_requests }

  before_action :verify_api_token

  def create
    lead = ConsultLead.new(lead_params)
    if lead.save
      UatMailer.consult_lead_received(lead).deliver_later
      render json: { ok: true, id: lead.id }, status: :created
    else
      render json: { ok: false, errors: lead.errors.full_messages }, status: :unprocessable_entity
    end
  end

  private
    def verify_api_token
      expected = ENV["CONSULT_API_TOKEN"].to_s
      if expected.blank?
        render json: { ok: false, error: "CONSULT_API_TOKEN 未設定" }, status: :service_unavailable
        return
      end

      provided = request.authorization.to_s.delete_prefix("Bearer ").strip
      unless provided.bytesize == expected.bytesize && ActiveSupport::SecurityUtils.secure_compare(provided, expected)
        render json: { ok: false, error: "未授權" }, status: :unauthorized
      end
    end

    def lead_params
      params.expect(consult_lead: [
        :name, :company_or_role, :email, :whatsapp, :instagram, :team_size,
        :top_bottleneck, :weekly_hours_spent, :current_tools,
        :ai_tools, :ai_paid_status, :timeline, :budget_range, :notes
      ])
    end
end
