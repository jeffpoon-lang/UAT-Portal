# UAT 進度通知：客報問題、交結果、簽署 → 通知你（admin）；
# IT 記低修正、開新 round → 通知客戶。冇收件人就唔寄。
class UatMailer < ApplicationMailer
  # 客報咗 Fail 或者測唔到
  def problem_reported(result)
    @result = result
    @round = result.uat_round
    @project = @round.project
    mail to: admin_emails, subject: "[UAT] #{@project.client.name} 報咗 #{result.test_case.code} #{result.status_label}"
  end

  # 客交咗 round 結果，有嘢要改
  def round_submitted(round)
    @round = round
    @project = round.project
    mail to: admin_emails, subject: "[UAT] #{@project.name} Round #{round.number} 已交回，#{round.failing_results.size} 條要修正"
  end

  def signed_off(sign_off)
    @sign_off = sign_off
    @project = sign_off.project
    mail to: admin_emails, subject: "[UAT] #{@project.name} 已簽署（#{sign_off.doc_number}）"
  end

  # IT 記低咗改咗乜，請客再測
  def fix_recorded(result)
    @result = result
    @round = result.uat_round
    @project = @round.project
    mail to: client_emails(@project), subject: "[UAT] #{@project.name}：#{result.test_case.code} 已修正"
  end

  def round_opened(round)
    @round = round
    @project = round.project
    mail to: client_emails(@project), subject: "[UAT] #{@project.name}：Round #{round.number} 可以開始測試"
  end

  # 新客填咗公開見面前置問卷（/consult）
  def consult_lead_received(lead)
    @lead = lead
    mail to: admin_emails, subject: "[見客問卷] #{@lead.name}（#{@lead.company_or_role}）填咗表"
  end

  private
    def admin_emails = User.role_admin.pluck(:email_address)
    def client_emails(project) = project.client.users.role_client.pluck(:email_address)

    # 冇人收就唔寄（例如客戶未開 login）
    def mail(to:, **)
      return if to.blank?

      super(to: to, **)
    end
end
