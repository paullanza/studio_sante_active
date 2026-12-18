# « Feuille de temps » and « Feuilles de temps ».
#
# - show: one staff member's timesheet for a pay period, the current one by
#   default (Timesheet.period_from_param keeps it between the first kept
#   period and the current one). The signed-in staff member's own at
#   /feuille-de-temps; anyone's from the period page at
#   /feuilles-de-temps/personnel/:user_id, with « ‹ Précédent » and
#   « Suivant › » through the period page's list.
# - index: the period page, every staff member of the period
#   (Timesheet.staff_in) the viewer may see, with each week's totals by pay
#   category.
class TimesheetsController < ApplicationController
  before_action :authenticate_user!

  def index
    authorize Timesheet
    @period = Timesheet.period_from_param(params[:periode])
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
    load_neighbours
  end

  private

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
