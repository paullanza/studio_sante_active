# Hours corrections on « Feuille de temps » (TimesheetCorrection), shown as
# « Ajustements », in their panel: « Ajouter l'ajustement » and « Supprimer ».
# Who may, in which columns and until when is TimesheetCorrectionPolicy's
# call; the column, hours, day worked and note are checked by
# TimesheetCorrection. A change to someone else's timesheet goes in its log;
# on a Transmise timesheet (a super admin's change) it needs a reason and
# shows at the top of the timesheet.
#
# Saved or removed, Turbo Streams draw the « Ajustements » row and panel
# again, with the totals (which include it), the journal and the changes
# after transmission, so the panel stays open. A refused correction draws
# the form again with its errors. Without Turbo it goes back to the
# timesheet, with the errors in the flash when refused.
class TimesheetCorrectionsController < ApplicationController
  before_action :authenticate_user!

  def create
    @timesheet = Timesheet.find(params.dig(:timesheet_correction, :timesheet_id))
    @correction = @timesheet.corrections.build(author: current_user)
    @correction.assign_attributes(permitted_attributes(@correction))
    authorize @correction

    if @correction.add(by: current_user, reason: reason_param)
      changed("Ajustement ajouté.")
    else
      refused
    end
  end

  def destroy
    correction = TimesheetCorrection.find(params[:id])
    authorize correction
    @timesheet = correction.timesheet

    if correction.remove(by: current_user, reason: reason_param)
      changed("Ajustement supprimé.")
    else
      not_removed(correction.errors.full_messages.to_sentence)
    end
  end

  private

  # A super admin's reason for changing a Transmise timesheet.
  def reason_param
    params.dig(:timesheet_correction, :reason).to_s
  end

  def changed(notice)
    respond_to do |format|
      format.turbo_stream do
        flash.now[:notice] = notice
        render turbo_stream: changed_streams(Timesheet.find(@timesheet.id))
      end
      format.html { redirect_to helpers.timesheet_page_path(@timesheet), notice: notice, status: :see_other }
    end
  end

  # Everything an ajustement changes on the page.
  def changed_streams(timesheet)
    [
      turbo_stream.replace("timesheet_adjustments_row", partial: "timesheets/adjustments", locals: { timesheet: timesheet }),
      turbo_stream.replace("ajustements", partial: "timesheets/adjustments_panel", locals: { timesheet: timesheet }),
      turbo_stream.replace("timesheet_totals", partial: "timesheets/totals", locals: { timesheet: timesheet }),
      turbo_stream.replace("timesheet_log", partial: "timesheets/log", locals: { timesheet: timesheet }),
      turbo_stream.replace("timesheet_transmitted_changes", partial: "timesheets/transmitted_changes", locals: { timesheet: timesheet }),
      turbo_stream.update("flash", partial: "shared/flash")
    ]
  end

  def refused
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("timesheet_correction_form",
                                                  partial: "timesheets/correction_form",
                                                  locals: { timesheet: @timesheet, correction: @correction }),
               status: :unprocessable_content
      end
      format.html do
        redirect_to helpers.timesheet_page_path(@timesheet), alert: @correction.errors.full_messages.to_sentence, status: :see_other
      end
    end
  end

  def not_removed(alert)
    respond_to do |format|
      format.turbo_stream do
        flash.now[:alert] = alert
        render turbo_stream: turbo_stream.update("flash", partial: "shared/flash"), status: :unprocessable_content
      end
      format.html { redirect_to helpers.timesheet_page_path(@timesheet), alert: alert, status: :see_other }
    end
  end
end
