# « Feuille de temps » and « Feuilles de temps ».
#
# - show: one staff member's timesheet for a pay period, the current one by
#   default (Timesheet.period_from_param keeps it between the first kept
#   period and the current one). The signed-in staff member's own at
#   /feuille-de-temps, someone else's at /feuilles-de-temps/personnel/:user_id.
# - index: the period page, every staff member of the period
#   (Timesheet.staff_in) the viewer may see, with each week's totals by pay
#   category.
class TimesheetsController < ApplicationController
  before_action :authenticate_user!

  def index
    authorize Timesheet
    @period = Timesheet.period_from_param(params[:periode])
    @periods = Timesheet.periods
    staff = Timesheet.staff_in(@period).order(:last_name, :first_name, :id).to_a
    staff.each { |user| Timesheet.for(user, @period) }
    @timesheets = policy_scope(Timesheet).where(starts_on: @period.starts_on, user_id: staff.map(&:id))
                                         .includes(:user).sort_by { |t| [ t.user.last_name.to_s, t.user.first_name.to_s, t.user_id ] }
  end

  def show
    owner = params[:user_id] ? User.find(params[:user_id]) : current_user
    period = Timesheet.period_from_param(params[:periode])
    # Checked before the timesheet is created, so a refused request stores nothing.
    authorize Timesheet.new(user: owner, starts_on: period.starts_on)

    @timesheet = Timesheet.for(owner, period)
    authorize @timesheet
    @periods = Timesheet.periods
  end
end
