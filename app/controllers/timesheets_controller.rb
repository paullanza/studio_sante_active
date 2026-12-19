# « Feuille de temps » and « Feuilles de temps ».
#
# - show: one staff member's timesheet for a pay period, the current one by
#   default (Timesheet.period_from_param keeps it between the first kept
#   period and the current one). The signed-in staff member's own at
#   /feuille-de-temps; anyone's at /feuille-de-temps?personnel=<user id>.
#   Those who see the period page get « ‹ Précédent », « Suivant › » and a
#   staff menu through its list on every timesheet, their own included. `?jour=` opens a day's
#   panel, or « ajustements », on load.
# - index: the period page, every active staff member of the period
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
    @timesheets = period_timesheets(@period)
    # What « Transmettre les vérifiées » transmits: inactive staff's too.
    @verified_count = policy_scope(Timesheet).where(starts_on: @period.starts_on, status: :verifiee).count
  end

  def show
    owner = params[:personnel].present? ? User.find(params[:personnel]) : current_user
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

  # The period page's timesheets, in its order, as the viewer may see them:
  # the one list the page, the pager and the staff menu read. An inactive
  # staff member is left out while their timesheet has no hours for the
  # period (ajustements included); with hours they stay, so no pay drops out
  # of the review. Display only: every timesheet is still transmitted, in
  # the CSV and open by URL. Reads hours only (Timesheet#totals_only!).
  def period_timesheets(period)
    policy_scope(Timesheet.for_staff_in(period)).includes(:user).to_a
      .each(&:totals_only!)
      .reject { |timesheet| !timesheet.user.active? && timesheet.hours.total.round(2).zero? }
  end

  # « ‹ Précédent », « Suivant › » and the staff menu on any timesheet, for
  # those who see the period page: its staff for the same period, in its
  # order. `staff` is [[name, user id], …] and `names` their names by id;
  # `previous` and `next` are user ids, nil at the ends. A timesheet whose
  # owner isn't on the list (an admin's account newer than the period, an
  # inactive staff member without hours) has no position, and « Suivant › »
  # starts at the first.
  def load_neighbours
    @neighbours = { shown: false, previous: nil, next: nil, position: nil, count: 0, staff: [], names: {} }
    return unless policy(Timesheet).index?

    staff = period_timesheets(@timesheet.period).map { |timesheet| [ timesheet.user.full_name, timesheet.user_id ] }
    ids = staff.map(&:last)
    index = ids.index(@timesheet.user_id)
    @neighbours.merge!(shown: true, staff: staff, names: staff.to_h(&:reverse), count: ids.size)
    if index
      @neighbours.merge!(previous: (ids[index - 1] if index.positive?), next: ids[index + 1], position: index + 1)
    else
      @neighbours[:next] = ids.first
    end
  end
end
