# The dashboard: every role's landing page. It shows the services to follow,
# each with its flags (ServiceWatch), the count tiles that filter them
# (?filtre=) and the last 4 weeks of séances against the 4 weeks before.
#
# Scope: an employee sees their own services. Managers and above see the
# team (every trainer's services, the team's totals and a card per staff
# member), one trainer (?entraineur=<id>), or their own (?vue=moi). Admins
# also get the administration section.
class DashboardsController < ApplicationController
  before_action :authenticate_user!
  layout "studio"

  WINDOW_DAYS = 28
  PER_PAGE = 50

  def show
    authorize :dashboard, :show?

    @filter = ServiceWatch.filter_key(params[:filtre])
    @team = policy(:dashboard).team?
    @trainer = @team && params[:entraineur].present? ? policy_scope(User).find_by(id: params[:entraineur]) : nil
    @scope = if @trainer then :trainer
    elsif @team && params[:vue] != "moi" then :team
    else :mine
    end
    # The params that stay when a tile or a page changes.
    @scope_params = { entraineur: @trainer&.id, vue: ("moi" if @team && @scope == :mine) }.compact

    @watch = @scope == :team ? ServiceWatch.for_team : ServiceWatch.for_user(@trainer || current_user)
    @pagy, @lines = pagy(@watch.lines(@filter), limit: PER_PAGE)
    ServiceWatch.preload_clients(@lines)
    @trainer_names = trainer_names(@lines) if @scope == :team

    load_activity
    load_administration if @scope != :trainer && policy(:dashboard).administration?
  end

  private

  # The header line's figures, and for the team the cards' rows.
  def load_activity
    window = StaffOverview::Window.last(WINDOW_DAYS)
    previous = window.previous
    people = if @scope == :team
      policy_scope(User).where(active: true).order(role: :desc, last_name: :asc, first_name: :asc).to_a
    else
      [ @trainer || current_user ]
    end

    @overview = StaffOverview.new(people, window)
    rows = @overview.rows
    @activity = { sessions: rows.sum(&:sessions), absences: rows.sum(&:absences), moins24: rows.sum(&:moins24) }
    @previous_sessions = StaffOverview.new(people, previous, today: previous.ends_on).rows.sum(&:sessions)
    @unattended = ServiceWatch.unattended_count if @scope == :team
  end

  # What waits on admins, studio-wide: this pay period's confirmations,
  # allocations to set and consultations to link.
  def load_administration
    @period = PayPeriod.containing(Date.current)
    @administration = {
      sessions_to_confirm: Session.unconfirmed.in_period(@period).count,
      consultations_to_confirm: Consultation.unconfirmed.in_period(@period).count,
      allocations_to_define: ServiceDefinition.to_define.count,
      consultations_to_link: Consultation.to_link.count
    }
  end

  # { user id => full name } for the trainers on this page's lines.
  def trainer_names(lines)
    User.where(id: lines.flat_map(&:trainer_ids).uniq).to_h { |u| [ u.id, u.full_name ] }
  end
end
