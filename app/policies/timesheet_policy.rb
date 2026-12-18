# frozen_string_literal: true

# Timesheets (« Feuille de temps », « Feuilles de temps »).
#
# - Everyone sees their own timesheet, behind the `timesheet` switch.
# - Managers and above see everyone's (the period page and each timesheet),
#   behind the `timesheet_transmission` switch. As on « Personnel »
#   (ADR 0003), managers don't see the super admin's.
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

  # « Non confirmée » markers on a timesheet: only admins confirm séances and
  # consultations, so only they need to see what is left to confirm.
  def show_unconfirmed?
    admin_or_above?
  end

  # « Catégorie à définir » on a séance whose allocation has no pay category
  # (it still counts under Entraînement privé for everyone): only admins can
  # set the category.
  def show_category_to_define?
    admin_or_above?
  end

  # The timesheets each role may see: their own, plus everyone's for those
  # who see the period page (managers: all but the super admin's).
  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user
      return scope.all if admin_or_above?
      return scope.where(user_id: user.id) unless TimesheetPolicy.new(user, Timesheet).index?

      scope.where.not(user_id: User.super_admin.select(:id))
    end
  end

  private

  def released?
    admin_or_above? || FeatureSwitch.on?(:timesheet)
  end

  def others_visible?
    index? && (admin_or_above? || !record.user&.super_admin?)
  end
end
