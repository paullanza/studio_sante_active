# Entered hours on « Feuille de temps »: one day's hours in one column
# (Admin, CEG, Comptoir, Dossiers), saved in place as the staff member leaves
# the cell. Who may type, and until when, is TimesheetPolicy#enter_hours?;
# the day and the value are checked by TimesheetEntry. A change to someone
# else's timesheet goes in its log (Timesheet#enter_hours).
#
# Turbo Stream answers replace the cell, the day's total (in the grid and
# in its panel), the top bar of totals and the journal; a refused value
# stays in its cell, marked, with the reason in the flash. Without Turbo it
# redirects back to the timesheet.
class TimesheetEntriesController < ApplicationController
  before_action :authenticate_user!

  def update
    # Its answer draws hours only, never the days' clients.
    @timesheet = Timesheet.find(params[:timesheet_id]).totals_only!
    authorize @timesheet, :enter_hours?

    attributes = entry_params
    @entry = @timesheet.enter_hours(worked_on: parse_date(attributes[:worked_on]), column: attributes[:column].to_s,
                                    hours: attributes[:hours].to_s, by: current_user)
    @entry.errors.any? ? refused : saved
  end

  private

  def entry_params
    params.expect(timesheet_entry: %i[worked_on column hours])
  end

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  def saved
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          cell_stream,
          turbo_stream.update(helpers.timesheet_day_total_id(@entry.worked_on), helpers.timesheet_hours(day.hours.total)),
          turbo_stream.replace(helpers.timesheet_day_summary_id(@entry.worked_on), partial: "timesheets/day_summary", locals: { day: day }),
          turbo_stream.replace("timesheet_totals", partial: "timesheets/totals", locals: { timesheet: @timesheet }),
          turbo_stream.replace("timesheet_log", partial: "timesheets/log", locals: { timesheet: @timesheet }),
          turbo_stream.update("flash", "")
        ].compact
      end
      format.html { redirect_to helpers.timesheet_page_path(@timesheet), status: :see_other }
    end
  end

  def refused
    message = "#{helpers.timesheet_cell_label(@entry.column, @entry.worked_on)} : #{@entry.errors.map(&:message).first}"
    respond_to do |format|
      format.turbo_stream do
        flash.now[:alert] = message
        render turbo_stream: [ cell_stream, turbo_stream.update("flash", partial: "shared/flash") ].compact, status: :unprocessable_entity
      end
      format.html { redirect_to helpers.timesheet_page_path(@timesheet), alert: message, status: :see_other }
    end
  end

  # A day outside the period or a column that isn't entered has no cell on
  # the page; only the flash says why.
  def cell_stream
    return unless @entry.worked_on && @timesheet.period.range.cover?(@entry.worked_on) &&
                  Timesheet::ENTERED_COLUMNS.include?(@entry.column.to_sym)

    turbo_stream.replace(helpers.timesheet_cell_id(@entry.worked_on, @entry.column),
                         partial: "timesheets/entry_cell",
                         locals: { timesheet: @timesheet, date: @entry.worked_on, column: @entry.column.to_sym,
                                   hours: day.hours[@entry.column.to_sym], entry: @entry,
                                   editable: policy(@timesheet).enter_hours_on?(@entry.worked_on) })
  end

  def day
    @timesheet.days.find { |d| d.date == @entry.worked_on }
  end
end
