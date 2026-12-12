# « Feuille de temps »: the signed-in staff member's timesheet for a pay
# period, the current one by default (Timesheet.period_from_param keeps it
# between the first kept period and the current one).
class TimesheetsController < ApplicationController
  before_action :authenticate_user!

  def show
    # Checked before the timesheet is created, so a refused request stores nothing.
    authorize Timesheet, :mine?

    @timesheet = Timesheet.for(current_user, Timesheet.period_from_param(params[:periode]))
    authorize @timesheet
    @periods = Timesheet.periods
  end
end
