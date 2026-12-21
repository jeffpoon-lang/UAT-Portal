# 客戶睇自己系統嘅網址、帳戶、健康狀態同支援資料
class Portal::SystemsController < Portal::BaseController
  def index
    @projects = project_scope.includes(:system_links).order(updated_at: :desc)
    @links = SystemLink.ordered(@projects.flat_map(&:system_links))
  end

  def show
    @project = project_scope.find(params[:project_id])
    @groups = SystemLink.grouped(@project.system_links)
  end
end
