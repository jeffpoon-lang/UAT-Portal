# 客報 Fail／測唔到之後，IT 寫低改咗乜：客收到 email，喺 portal 睇到再測
class Admin::TestResultFixesController < Admin::BaseController
  def create
    project = Project.find(params[:project_id])
    round = project.uat_rounds.find(params[:uat_round_id])
    result = round.test_results.find(params[:test_result_id])

    result.record_fix!(params[:fix_note])
    UatMailer.fix_recorded(result).deliver_later
    notice = round.status_open? ? "已記低 #{result.test_case.code} 嘅修正，已通知客戶再測" : "已記低 #{result.test_case.code} 嘅修正，開下一個 round 時客戶會見到"
    redirect_to admin_project_uat_round_path(project, round, anchor: helpers.dom_id(result)), notice: notice, status: :see_other
  rescue UatRound::NotAllowed => e
    redirect_to admin_project_uat_round_path(project, round), alert: e.message, status: :see_other
  end
end
