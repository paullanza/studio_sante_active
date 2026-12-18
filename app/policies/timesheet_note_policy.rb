# frozen_string_literal: true

# Day notes on a timesheet (TimesheetNote). For now the staff member adds
# notes to their own timesheet, and edits and deletes the notes they wrote,
# while it is open (Timesheet#open?: until the end of the Sunday after the
# period). Managers' and admins' rights on others' notes come with ENG-82.
#
# Released with the timesheet: TimesheetPolicy#show? checks the `timesheet`
# feature switch.
class TimesheetNotePolicy < ApplicationPolicy
  # One note as shown in its cell (« Annuler » in its edit form).
  def show?
    timesheet = record.timesheet
    timesheet.present? && TimesheetPolicy.new(user, timesheet).show?
  end

  def create?
    show? && record.timesheet.open?
  end

  def update?
    create? && record.author_id == user.id
  end

  def destroy?
    update?
  end

  def permitted_attributes_for_create
    %i[day body]
  end

  def permitted_attributes_for_update
    %i[body]
  end
end
