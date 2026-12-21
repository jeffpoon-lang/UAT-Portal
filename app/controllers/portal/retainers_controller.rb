# 客戶睇自己嘅 retainer：本月用量、通知終止狀態、交接清單、Stripe 訂閱管理
class Portal::RetainersController < Portal::BaseController
  before_action :set_plan

  def show
    @today = Date.current
  end

  def billing_portal
    return redirect_to(portal_retainer_path, alert: "未啟用網上訂閱管理") unless @plan.stripe_manageable?

    portal_url = StripeService.create_billing_portal_session(
      customer_id: @plan.stripe_customer_id,
      return_url: portal_retainer_url
    )
    redirect_to portal_url, allow_other_host: true, status: :see_other
  rescue StripeService::Error => e
    redirect_to portal_retainer_path, alert: "暫時未能開啟訂閱管理：#{e.message}"
  end

  private
    def set_plan
      @plan = Current.user.client&.retainer_plan
      redirect_to(portal_projects_path, alert: "未有月費維護合約") unless @plan
    end
end
