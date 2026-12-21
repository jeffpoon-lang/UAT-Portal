class Portal::ProjectsController < Portal::BaseController
  def index
    @projects = project_scope.includes(:system_links).order(updated_at: :desc)
    @system_links = SystemLink.ordered(@projects.flat_map(&:system_links))
  end

  def show
    @project = project_scope.find(params[:id])
  end
end
