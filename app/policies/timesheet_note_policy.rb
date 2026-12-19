# frozen_string_literal: true

# Day notes on a timesheet (TimesheetNote). Whoever may enter hours on a
# timesheet (TimesheetPolicy#enter_hours?: the owner and managers while it is
# open, admins until it is Transmise) adds notes to it, and edits and deletes
# the notes they wrote. Admins and super admins also delete anyone's note,
# until Transmise.
#
# Released with the timesheet: TimesheetPolicy checks the feature switches.
class TimesheetNotePolicy < ApplicationPolicy
  # One note as shown in its cell (« Annuler » in its edit form).
  def show?
    timesheet_policy&.show? || false
  end

  def create?
    timesheet_policy&.enter_hours? || false
  end

  def update?
    create? && record.author_id == user.id
  end

  def destroy?
    update? || (admin_or_above? && create?)
  end

  def permitted_attributes_for_create
    %i[day body]
  end

  def permitted_attributes_for_update
    %i[body]
  end

  private

  def timesheet_policy
    record.timesheet && TimesheetPolicy.new(user, record.timesheet)
  end
end
