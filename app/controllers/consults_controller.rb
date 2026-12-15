# 公開見面前置問卷（免登入）：俾新見嘅朋友或老闆傾偈前 2 分鐘填好背景
class ConsultsController < ApplicationController
  layout "public"
  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to consult_path, alert: "提交得太密，請過幾分鐘再試" }

  def show
    @lead = ConsultLead.new
    @selected_bottlenecks = []
    @selected_tools = []
    @bottleneck_other = ""
    @tool_other = ""
  end

  def create
    # Honeypot：機械人填咗隱藏欄位就直接扮成功，唔入庫、唔寄信
    if params[:website].present?
      redirect_to thanks_consult_path
      return
    end

    @selected_bottlenecks = Array(params[:bottleneck_picks]).map(&:to_s)
    @selected_tools = Array(params[:tool_picks]).map(&:to_s)
    @bottleneck_other = params[:bottleneck_other].to_s
    @tool_other = params[:tool_other].to_s
    @lead = build_lead

    if @lead.save
      UatMailer.consult_lead_received(@lead).deliver_later
      redirect_to thanks_consult_path
    else
      render :show, status: :unprocessable_entity
    end
  end

  def thanks
  end

  private
    def lead_params
      params.expect(consult_lead: [
        :name, :company_or_role, :email, :whatsapp, :team_size,
        :top_bottleneck, :weekly_hours_spent, :current_tools,
        :timeline, :budget_range, :notes
      ])
    end

    def build_lead
      attrs = lead_params.to_h
      picked_bottlenecks = @selected_bottlenecks.filter_map { |v| v.strip.presence }
      extra_bottleneck = @bottleneck_other.strip.presence
      if picked_bottlenecks.any? || extra_bottleneck.present?
        attrs["top_bottleneck"] = (picked_bottlenecks + [ extra_bottleneck ]).compact.join("\n")
      end

      picked_tools = @selected_tools.filter_map { |v| v.strip.presence }
      extra_tool = @tool_other.strip.presence
      if picked_tools.any? || extra_tool.present?
        attrs["current_tools"] = (picked_tools + [ extra_tool ]).compact.join("、")
      end

      ConsultLead.new(attrs)
    end
end
