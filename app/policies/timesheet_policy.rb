# frozen_string_literal: true

# Timesheets (« Feuille de temps »). For now every staff member sees only
# their own; managers and admins get others' timesheets in a later ticket.
#
# Released behind the `timesheet` feature switch: while it is off, only
# admins and super admins see the page and its nav link. Nothing else checks
# the switch: controllers and views ask this policy.
class TimesheetPolicy < ApplicationPolicy
  # The « Feuille de temps » nav link: the signed-in staff member's own
  # timesheet (authorize Timesheet, :mine?).
  def mine?
    user.present? && released?
  end

  def show?
    mine? && record.user_id == user.id
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      user ? scope.where(user_id: user.id) : scope.none
    end
  end

  private

  def released?
    admin_or_above? || FeatureSwitch.on?(:timesheet)
  end
end
