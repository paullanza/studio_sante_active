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

  # Typing entered hours (Admin, CEG, Comptoir, Dossiers): the owner, while
  # the timesheet is open (Timesheet#open?, the one lock, which timesheet
  # statuses replace in ENG-83). Managers and admins get others' later.
  def enter_hours?
    show? && record.open?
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

  # The « Décimal / hh:mm » display switch (ENG-231), and hh:mm hours where
  # it was chosen. Behind its own `timesheet_hhmm` switch: while it is off,
  # only admins and super admins have it.
  def choose_hours_format?
    mine? && (admin_or_above? || FeatureSwitch.on?(:timesheet_hhmm))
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
