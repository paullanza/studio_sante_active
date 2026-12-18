# frozen_string_literal: true

# Day notes on a timesheet (TimesheetNote). For now the staff member adds
# notes to their own timesheet and deletes their own notes while it is open
# (Timesheet#open?: until the end of the Sunday after the period). Managers'
# and admins' rights on others' notes come with ENG-82.
#
# Released with the timesheet: TimesheetPolicy#show? checks the `timesheet`
# feature switch.
class TimesheetNotePolicy < ApplicationPolicy
  def create?
    timesheet = record.timesheet
    timesheet.present? && TimesheetPolicy.new(user, timesheet).show? && timesheet.open?
  end

  def destroy?
    create? && record.author_id == user.id
  end

  def permitted_attributes
    %i[day body]
  end
end
