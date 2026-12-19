# frozen_string_literal: true

# Hours corrections (TimesheetCorrection) on a timesheet. Whoever may add one
# to that timesheet (TimesheetPolicy#add_corrections?) adds it in a column
# they may correct (TimesheetPolicy#correct_column?: computed columns are for
# admins and super admins), and removes one the same way, while the
# timesheet is still editable for them. Nobody removes an automatic
# correction (ADR 0004): it follows its séance.
#
# Released with `timesheet_corrections`: TimesheetPolicy checks the switch.
class TimesheetCorrectionPolicy < ApplicationPolicy
  def create?
    allowed?
  end

  def destroy?
    !record.automatic? && allowed?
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
