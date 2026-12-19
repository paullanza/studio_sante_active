# The payroll downloads on « Feuilles de temps » (admins and super admins,
# TimesheetPolicy#download?): one pay period's timesheets as CSV
# (TimesheetPayrollCsv), the same staff in the same order as the period
# page. `?periode=` picks the period; without it, the period the page opens
# on (the oldest not yet Transmise).
#
# - weekly: two rows per staff member, week 1 and week 2.
# - period: one row per staff member, the period's totals.
#
# Built inline: one period's totals for the staff list is small.
class TimesheetExportsController < ApplicationController
  before_action :authenticate_user!

  def weekly
    send_payroll(:weekly)
  end

  def period
    send_payroll(:period)
  end

  private

  def send_payroll(kind)
    authorize Timesheet, :download?
    period = params[:periode].present? ? Timesheet.period_from_param(params[:periode]) : Timesheet.oldest_not_transmitted_period
    timesheets = policy_scope(Timesheet.for_staff_in(period)).includes(:user).to_a
    csv = TimesheetPayrollCsv.new(period, timesheets)
    send_data csv.public_send(kind), filename: csv.filename(kind), type: "text/csv; charset=utf-8"
  end
end
