class Admin::LeadsController < Admin::BaseController
  FILTERS = {
    "open" => "跟進中",
    "new_lead" => "新填表",
    "won" => "已成交",
    "all" => "全部"
  }.freeze

  before_action :set_lead, only: %i[show update convert]

  def index
    @filter = FILTERS.key?(params[:filter]) ? params[:filter] : "open"
    scope = ConsultLead.includes(:converted_client).recent
    @leads = case @filter
    when "open" then scope.open_inbox
    when "new_lead" then scope.status_new_lead
    when "won" then scope.status_won
    else scope
    end
  end

  def show
  end

  def update
    if @lead.update(lead_params)
      redirect_to admin_lead_path(@lead), notice: "已更新跟進紀錄"
    else
      render :show, status: :unprocessable_entity
    end
  end

  def convert
    client = @lead.convert_to_client!(code: params[:client_code].to_s.strip.presence)
    redirect_to admin_client_path(client), notice: "已將 #{@lead.name} 轉為正式客戶 #{client.name}（#{client.code}）"
  rescue ActiveRecord::RecordInvalid => e
    redirect_to admin_lead_path(@lead), alert: "未能轉為正式客戶：#{e.record.errors.full_messages.to_sentence}"
  end

  private
    def set_lead = @lead = ConsultLead.find(params[:id])

    def lead_params
      params.expect(consult_lead: [ :status, :notes ])
    end
end
