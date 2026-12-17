class Portal::TicketsController < Portal::BaseController
  before_action :set_project, only: %i[new create show]
  before_action :set_ticket_for_action, only: %i[reorder accept]

  def index
    @client = resolved_client
    @plan = @client&.retainer_plan
    @projects = project_scope.includes(:client).order(updated_at: :desc)
    @new_ticket_project = @projects.find(&:accepts_tickets?)
    tickets = Ticket.joins(:project).merge(project_scope).includes(:project)

    if @plan&.buffet?
      @backlog_tickets = tickets.status_open.ordered_queue.to_a
      @active_tickets = tickets.status_in_progress.ordered_queue.to_a
      @review_tickets = tickets.status_waiting_client.order(updated_at: :desc).to_a
      @done_tickets = tickets.status_resolved.order(resolved_at: :desc, updated_at: :desc).limit(12).to_a
    else
      @tickets = tickets.order(created_at: :desc).to_a
    end
  end

  def new
    return redirect_to(portal_project_path(@project), alert: "Project 上線之後先可以開 ticket") unless @project.accepts_tickets?

    @ticket = @project.tickets.build(priority: :normal)
  end

  def create
    @ticket = @project.tickets.build(ticket_params.merge(opened_by: Current.user))
    if @ticket.save
      redirect_to portal_project_ticket_path(@project, @ticket), notice: "已開 #{@ticket.doc_number}，處理之後會喺度更新"
    else
      render :new, status: :unprocessable_entity
    end
  end

  def show
    @ticket = @project.tickets.find(params[:id])
  end

  def reorder
    direction = params[:direction].to_s
    if @ticket.reorder_in_queue!(direction)
      redirect_to portal_tickets_path, notice: "已調整「#{@ticket.title}」排隊次序"
    else
      redirect_to portal_tickets_path, alert: "未能調整排隊次序（只可重排「排隊中」任務）"
    end
  end

  def accept
    unless @ticket.status_waiting_client?
      return redirect_to(portal_tickets_path, alert: "只有「待驗收」任務先可以確認收貨")
    end

    @ticket.update!(status: :resolved)
    redirect_to portal_tickets_path, notice: "已確認收貨：#{@ticket.title}，多謝你！"
  end

  private
    def set_project = @project = project_scope.find(params[:project_id])

    def set_ticket_for_action
      @ticket = Ticket.joins(:project).merge(project_scope).find(params[:id])
    end

    def resolved_client
      return Current.user.client unless Current.user.role_admin?

      params[:client_id].present? ? Client.find_by(id: params[:client_id]) : Client.joins(:retainer_plan).first
    end

    def ticket_params
      attrs = params.expect(ticket: [ :title, :body, :priority, :kind, :confirm_extra_round, screenshots: [] ])
      attrs[:screenshots] = Array(attrs[:screenshots]).compact_blank if attrs.key?(:screenshots)
      attrs
    end
end
