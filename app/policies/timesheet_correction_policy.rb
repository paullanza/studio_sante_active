# frozen_string_literal: true

# Hours corrections (TimesheetCorrection) on a timesheet. Whoever may add one
# to that timesheet (TimesheetPolicy#add_corrections?) adds it in a column
# they may correct (TimesheetPolicy#correct_column?: computed columns are for
# admins and super admins), and removes one the same way, while the
# timesheet is still editable for them. Automatic corrections (ADR 0004) are
# removed by admins and super admins only.
#
# Released with `timesheet_corrections`: TimesheetPolicy checks the switch.
class TimesheetCorrectionPolicy < ApplicationPolicy
  def create?
    allowed?
  end

  # An automatic correction: admins and super admins only
  # (TimesheetPolicy#remove_automatic_corrections?).
  def destroy?
    return allowed? unless record.automatic?

    TimesheetPolicy.new(user, record.timesheet).remove_automatic_corrections?
  end

  def permitted_attributes
    %i[column hours worked_on note]
  end

  private

  def allowed?
    policy = record.timesheet && TimesheetPolicy.new(user, record.timesheet)
    return false unless policy

    policy.add_corrections? && policy.correct_column?(record.column)
  end
end
