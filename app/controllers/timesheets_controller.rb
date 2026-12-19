# « Feuille de temps » and « Feuilles de temps ».
#
# - show: one staff member's timesheet for a pay period, the current one by
#   default (Timesheet.period_from_param keeps it between the first kept
#   period and the current one). The signed-in staff member's own at
#   /feuille-de-temps; anyone's from the period page at
#   /feuilles-de-temps/personnel/:user_id, with « ‹ Précédent » and
#   « Suivant › » through the period page's list. `?jour=` opens a day's
#   panel, or « ajustements », on load.
# - index: the period page, every staff member of the period
#   (Timesheet.staff_in) the viewer may see, with each week's totals by pay
#   category and each timesheet's status. Opens on the oldest period not yet
#   Transmise.
# - verify, reopen, transmit: an admin's status change on one timesheet
#   (Timesheet#verify!, #reopen!, #transmit!), back to its page.
# - transmit_period: « Transmettre » on the period page, for every Vérifiée
#   timesheet of the period the admin sees.
class TimesheetsController < ApplicationController
  before_action :authenticate_user!

  def index
    authorize Timesheet
    @period = params[:periode].present? ? Timesheet.period_from_param(params[:periode]) : Timesheet.oldest_not_transmitted_period
    @periods = Timesheet.periods
    @timesheets = period_timesheets(@period).includes(:user).to_a
  end

  def show
    owner = params[:user_id] ? User.find(params[:user_id]) : current_user
    period = Timesheet.period_from_param(params[:periode])
    # Checked before the timesheet is created, so a refused request stores nothing.
    authorize Timesheet.new(user: owner, starts_on: period.starts_on)

    @timesheet = Timesheet.for(owner, period)
    authorize @timesheet
    @periods = Timesheet.periods
    @open_panel = open_panel(params[:jour])
    load_neighbours
  end

  def verify
    change_status(:verify, "Feuille de temps vérifiée.")
  end

  def reopen
    change_status(:reopen, "Feuille de temps rouverte : elle est de nouveau fermée.")
  end

  def transmit
    change_status(:transmit, "Feuille de temps transmise.")
  end

  def transmit_period
    authorize Timesheet, :transmit_period?
    period = Timesheet.period_from_param(params[:periode])
    verified = policy_scope(Timesheet).where(starts_on: period.starts_on, status: :verifiee).order(:id).to_a
    count = verified.count { |timesheet| timesheet.transmit!(by: current_user) }
    notice = count.zero? ? "Aucune feuille de temps vérifiée à transmettre." : "#{count} #{count > 1 ? 'feuilles de temps transmises' : 'feuille de temps transmise'}."
    redirect_to timesheets_path(periode: period.to_param), notice: notice, status: :see_other
  end

  private

  # One status change on one timesheet, allowed by TimesheetPolicy (for its
  # current status). Refused when the status moved on in between.
  def change_status(transition, notice)
    timesheet = Timesheet.find(params[:id])
    authorize timesheet, :"#{transition}?"

    if timesheet.public_send(:"#{transition}!", by: current_user)
      redirect_to helpers.timesheet_page_path(timesheet), notice: notice, status: :see_other
    else
      redirect_to helpers.timesheet_page_path(timesheet), alert: "Le statut de cette feuille de temps a déjà changé.", status: :see_other
    end
  end

  # The panel `?jour=` opens on load: a day of the period (YYYY-MM-DD), or
  # « ajustements » for those who see them. Anything else opens none.
  def open_panel(value)
    return "ajustements" if value == "ajustements" && policy(@timesheet).show_corrections?

    date = Date.iso8601(value.to_s)
    date.iso8601 if @timesheet.period.range.cover?(date)
  rescue Date::Error
    nil
  end

  # The period page's timesheets, in its order, as the viewer may see them.
  def period_timesheets(period)
    policy_scope(Timesheet.for_staff_in(period))
  end

  # « ‹ Précédent » and « Suivant › » on a timesheet opened from the period
  # page: the staff members before and after it there, for the same period.
  # `shown` only there, for those who see the period page; `previous` and
  # `next` are user ids, nil at the ends.
  def load_neighbours
    @neighbours = { shown: false, previous: nil, next: nil, position: nil, count: 0 }
    return unless params[:user_id] && policy(Timesheet).index?

    @neighbours[:shown] = true

    ids = period_timesheets(@timesheet.period).pluck(:user_id)
    index = ids.index(@timesheet.user_id)
    return unless index

    @neighbours.merge!(previous: (ids[index - 1] if index.positive?), next: ids[index + 1],
                       position: index + 1, count: ids.size)
  end
end
