# frozen_string_literal: true

# Timesheets (« Feuille de temps », « Feuilles de temps »).
#
# - Everyone sees their own timesheet, behind the `timesheet` switch.
# - Managers and above see everyone's (the period page and each timesheet),
#   behind the `timesheet_transmission` switch. Super admins are apart:
#   nobody but the super admin themself sees a super admin's timesheet, on
#   the period page or anywhere else.
# - Entered hours and notes: the owner, and a manager on someone else's,
#   while the timesheet is open (Timesheet#open?); admins and super admins on
#   any timesheet, at any time. Computed hours are never typed.
#
# While a switch is off, only admins and super admins see what it hides.
# Nothing else checks the switches: controllers and views ask this policy.
class TimesheetPolicy < ApplicationPolicy
  # The « Feuille de temps » nav link: the signed-in staff member's own
  # timesheet.
  def mine?
    user.present? && released?
  end

  # « Feuilles de temps »: every staff member's totals for a period.
  def index?
    user.present? && (admin_or_above? || (manager? && released? && FeatureSwitch.on?(:timesheet_transmission)))
  end

  def show?
    return false unless user && record.user_id

    record.user_id == user.id ? mine? : others_visible?
  end

  # Typing entered hours (Admin, CEG, Comptoir, Dossiers) and adding notes:
  # admins and super admins at any time, everyone else while the timesheet is
  # open (Timesheet#open?, the one lock, which timesheet statuses replace in
  # ENG-83).
  def enter_hours?
    show? && (admin_or_above? || record.open?)
  end

  # One day's entered cells: as enter_hours?, for a day that has happened.
  def enter_hours_on?(date)
    enter_hours? && record.enterable_day?(date)
  end

  # « Catégorie à définir » on a séance whose allocation has no pay category
  # (it still counts under Entraînement privé for everyone): only admins can
  # set the category.
  def show_category_to_define?
    admin_or_above?
  end

  # Each hour on a timesheet with its hh:mm under it (« 1,1 » over
  # « 1 h 06 »). Behind its own `timesheet_hhmm` switch: while it is off,
  # only admins and super admins see it.
  def show_hhmm?
    mine? && (admin_or_above? || FeatureSwitch.on?(:timesheet_hhmm))
  end

  # The timesheets each role may see: their own, plus, for those who see the
  # period page, everyone's but the super admins'.
  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user

      own = scope.where(user_id: user.id)
      return own unless TimesheetPolicy.new(user, Timesheet).index?

      scope.where.not(user_id: User.super_admin.select(:id)).or(own)
    end
  end

  private

  def released?
    admin_or_above? || FeatureSwitch.on?(:timesheet)
  end

  def others_visible?
    index? && !record.user&.super_admin?
  end
end
