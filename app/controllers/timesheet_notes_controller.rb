# Day notes on « Feuille de temps » (TimesheetNote). Each change answers with
# a Turbo Stream that draws the day's Notes cell again, so the sheet keeps
# its scroll; plain HTML requests go back to the timesheet's period.
class TimesheetNotesController < ApplicationController
  before_action :authenticate_user!

  def create
    @timesheet = Timesheet.find(params.dig(:timesheet_note, :timesheet_id))
    @note = @timesheet.notes.build(author: current_user)
    authorize @note
    @note.assign_attributes(permitted_attributes(@note))
    saved = @note.save

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: notes_cell(@note.day, failed: (@note unless saved)),
               status: saved ? :ok : :unprocessable_content
      end
      format.html { redirect_to_timesheet(saved ? { notice: "Note ajoutée." } : { alert: @note.errors.full_messages.to_sentence }) }
    end
  end

  def destroy
    @note = TimesheetNote.find(params[:id])
    @timesheet = @note.timesheet
    authorize @note
    @note.destroy

    respond_to do |format|
      format.turbo_stream { render turbo_stream: notes_cell(@note.day) }
      format.html { redirect_to_timesheet(notice: "Note supprimée.") }
    end
  end

  private

  # The day's Notes cell, from a fresh copy of the timesheet. `failed` is a
  # note that didn't save, shown back in the open form with its error.
  # A day outside the period (a refused note) has no cell to draw.
  def notes_cell(day, failed: nil)
    return [] unless day && @timesheet.period.range.cover?(day)

    timesheet = Timesheet.find(@timesheet.id)
    turbo_stream.replace(helpers.timesheet_notes_cell_id(day),
                         partial: "timesheets/notes", locals: { timesheet: timesheet, date: day, failed: failed })
  end

  def redirect_to_timesheet(flash)
    redirect_to timesheet_path(periode: @timesheet.period.to_param), flash
  end
end
