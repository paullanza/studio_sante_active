# frozen_string_literal: true

# Timesheets (« Feuille de temps », « Feuilles de temps »).
#
# - Everyone sees their own timesheet, behind the `timesheet` switch.
# - Managers and above see everyone's (the period page and each timesheet),
#   behind the `timesheet_transmission` switch. Super admins are apart:
#   nobody but the super admin themself sees a super admin's timesheet, on
#   the period page or anywhere else.
# - Entered hours and notes: the owner, and a manager on someone else's,
#   while the timesheet is open (Timesheet#open?: Ouverte, up to the end of
#   the Sunday after the period); admins and super admins until it is
#   Transmise; nobody after. Computed hours are never typed.
# - Status (behind `timesheet_transmission` for non-admins): shown on both
#   timesheet pages. « Vérifier », « Rouvrir » and « Transmettre » are for
#   admins and super admins, where the status allows them.
# - A Transmise timesheet: only a super admin changes it (change_transmitted?).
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
    user.present? && (admin_or_above? || (manager? && released? && transmission_released?))
  end

  def show?
    return false unless user && record.user_id

    record.user_id == user.id ? mine? : others_visible?
  end

  # Typing entered hours (Admin, CEG, Comptoir, Dossiers) and adding notes:
  # admins and super admins until the timesheet is Transmise, everyone else
  # while it is open (Timesheet#open?). A Transmise timesheet changes only
  # through change_transmitted?.
  def enter_hours?
    show? && (admin_or_above? ? !record.transmise? : record.open?)
  end

  # One day's entered cells: as enter_hours?, for a day that has happened.
  def enter_hours_on?(date)
    enter_hours? && record.enterable_day?(date)
  end

  # The timesheet's status (« Ouverte », « Fermée »…), on « Feuille de
  # temps » and « Feuilles de temps ». Behind `timesheet_transmission`:
  # while it is off, only admins and super admins see it.
  def show_status?
    show? && transmission_released?
  end

  # A super admin's change to a Transmise timesheet (ADR 0004,
  # Timesheet#change_transmitted): super admins only, not admins, on any
  # timesheet they see, their own included. No feature switch: nobody else
  # can do it. Everyone who sees the timesheet sees the changes made.
  def change_transmitted?
    super_admin? && show? && record.transmise?
  end

  # « Vérifier »: Fermée → Vérifiée.
  def verify?
    admin_or_above? && show? && record.can_verify?
  end

  # « Rouvrir »: Vérifiée → Fermée.
  def reopen?
    admin_or_above? && show? && record.can_reopen?
  end

  # « Transmettre » on one timesheet: Fermée or Vérifiée → Transmise.
  def transmit?
    admin_or_above? && show? && record.can_transmit?
  end

  # « Transmettre » on the period page: every Vérifiée timesheet of the
  # period the viewer sees.
  def transmit_period?
    admin_or_above?
  end

  # « Télécharger (semaines) » and « Télécharger (période) » on the period
  # page: the payroll CSV. Admins only, so behind no switch.
  def download?
    admin_or_above?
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

  def transmission_released?
    admin_or_above? || FeatureSwitch.on?(:timesheet_transmission)
  end

  def others_visible?
    index? && !record.user&.super_admin?
  end
end
