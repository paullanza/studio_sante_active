# A super admin's change to a Transmise timesheet (ADR 0004): one day's hours
# in one column, entered or computed, with a reason (« Modifier la feuille
# transmise » on the timesheet). Who may is
# TimesheetPolicy#change_transmitted?; the rules are Timesheet#change_transmitted.
# Saved, it goes back to the timesheet, where the change shows at the top. A
# refused change draws the form again with its errors (Turbo Stream), or
# redirects with them in the flash without Turbo.
class TimesheetTransmittedChangesController < ApplicationController
  before_action :authenticate_user!

  def create
    @timesheet = Timesheet.find(params[:timesheet_id])
    authorize @timesheet, :change_transmitted?

    attributes = change_params
    @change = @timesheet.change_transmitted(worked_on: parse_date(attributes[:day]), column: attributes[:column].to_s,
                                            hours: attributes[:after].to_s, reason: attributes[:reason].to_s,
                                            by: current_user)
    if @change.persisted?
      redirect_to helpers.timesheet_page_path(@timesheet), notice: "Modification enregistrée.", status: :see_other
    else
      refused
    end
  end

  private

  def change_params
    params.expect(timesheet_log_entry: %i[day column after reason])
  end

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  def refused
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("timesheet_transmitted_change",
                                                  partial: "timesheets/transmitted_change_form",
                                                  locals: { timesheet: @timesheet, change: @change }),
               status: :unprocessable_entity
      end
      format.html do
        redirect_to helpers.timesheet_page_path(@timesheet), alert: @change.errors.full_messages.to_sentence, status: :see_other
      end
    end
  end
end
