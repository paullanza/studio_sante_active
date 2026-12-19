# Day notes on « Feuille de temps » (TimesheetNote), in the day's panel.
# Adding, editing and deleting answer with Turbo Streams that draw the day's
# notes again, its ✎ mark in the grid and the journal, so the page keeps its
# scroll and the panel stays open; plain HTML requests go back to the
# timesheet's period. Changes to someone else's timesheet go in its log
# (TimesheetNote#add, #revise, #remove). A note is edited in place in its own frame
# (dom_id(note)): « Modifier » loads the form (edit), « Annuler » the note
# back (show).
class TimesheetNotesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_note, only: %i[show edit update destroy]

  def show
    authorize @note
    render partial: "timesheets/note", locals: { note: @note }
  end

  def create
    @timesheet = Timesheet.find(params.dig(:timesheet_note, :timesheet_id))
    @note = @timesheet.notes.build(author: current_user)
    authorize @note
    @note.assign_attributes(permitted_attributes(@note))
    saved = @note.add(by: current_user)

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: notes_cell(@note.day, failed: (@note unless saved)),
               status: saved ? :ok : :unprocessable_content
      end
      format.html { redirect_to_timesheet(saved ? { notice: "Note ajoutée." } : { alert: @note.errors.full_messages.to_sentence }) }
    end
  end

  def edit
    authorize @note
    render partial: "timesheets/note_form", locals: { note: @note }
  end

  def update
    authorize @note
    saved = @note.revise(permitted_attributes(@note)[:body], by: current_user)

    respond_to do |format|
      format.turbo_stream do
        if saved
          render turbo_stream: notes_cell(@note.day)
        else
          render turbo_stream: turbo_stream.replace(helpers.dom_id(@note), partial: "timesheets/note_form", locals: { note: @note }),
                 status: :unprocessable_content
        end
      end
      format.html { redirect_to_timesheet(saved ? { notice: "Note modifiée." } : { alert: @note.errors.full_messages.to_sentence }) }
    end
  end

  def destroy
    authorize @note
    @note.remove(by: current_user)

    respond_to do |format|
      format.turbo_stream { render turbo_stream: notes_cell(@note.day) }
      format.html { redirect_to_timesheet(notice: "Note supprimée.") }
    end
  end

  private

  def set_note
    @note = TimesheetNote.find(params[:id])
    @timesheet = @note.timesheet
  end

  # The day's notes in its panel, its marks in the grid (✎) and the journal,
  # from a fresh copy of the timesheet. `failed` is a new note that didn't
  # save, shown back in the form with its error. A day outside the period (a
  # refused note) has nothing to draw.
  def notes_cell(day, failed: nil)
    return [] unless day && @timesheet.period.range.cover?(day)

    timesheet = Timesheet.find(@timesheet.id)
    [
      turbo_stream.replace(helpers.timesheet_notes_cell_id(day),
                           partial: "timesheets/notes", locals: { timesheet: timesheet, date: day, failed: failed }),
      turbo_stream.replace(helpers.timesheet_marks_id(day),
                           partial: "timesheets/day_marks", locals: { timesheet: timesheet, day: timesheet.totals_only!.days.find { |d| d.date == day } }),
      turbo_stream.replace("timesheet_log", partial: "timesheets/log", locals: { timesheet: timesheet })
    ]
  end

  def redirect_to_timesheet(flash)
    redirect_to helpers.timesheet_page_path(@timesheet), flash
  end
end
