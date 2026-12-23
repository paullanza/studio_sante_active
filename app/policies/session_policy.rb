# frozen_string_literal: true

# Sessions are the record of trainer work. Everyone logs their own; admins
# manage all of them, confirmed or not.
class SessionPolicy < ApplicationPolicy
  BASE_ATTRIBUTES = [:fliip_user_id, :fliip_service_id, :present, :duration, :note].freeze

  def create?
    user.present?
  end

  # Employees and managers: only their own, and only while unconfirmed. A
  # séance in a semi-privé is edited with its whole group, so none of the
  # group's séances may be confirmed either.
  def update?
    admin_or_above? || own_unconfirmed?
  end

  def destroy?
    update?
  end

  # Deleting a semi-privé and all its séances: whoever may delete one of them.
  def destroy_group?
    record.semi_prive_group_id.present? && destroy?
  end

  def row?
    user.present?
  end

  # Pulls new clients from the Fliip API, for when a client is missing from
  # the booking form.
  def refresh_clients?
    user.present?
  end

  # Booking a semi-privé service as a group of 2 to 4 clients (SemiPriveGroup).
  # Released behind the `timesheet` feature switch: while it is off, admins
  # and super admins book groups, and everyone else books a semi-privé
  # service as a single séance, as before. SessionsController passes the
  # answer to the séance (Session#semi_prive_group_required).
  def book_semi_prive_group?
    user.present? && (admin_or_above? || FeatureSwitch.on?(:timesheet))
  end

  # Choosing or changing the trainer (user_id).
  def change_owner?
    admin_or_above?
  end

  # « Non confirmée » / « Confirmée le … »: only admins, who confirm for
  # payroll. Nobody else can act on it.
  def show_confirmation?
    admin_or_above?
  end

  def permitted_attributes
    change_owner? ? BASE_ATTRIBUTES + [:user_id] : BASE_ATTRIBUTES
  end

  private

  def own_unconfirmed?
    user.present? && !record.confirmed? && record.user_id == user.id && !semi_prive_confirmed?
  end

  # Whether another séance of this séance's semi-privé is confirmed. Reads the
  # group's séances as loaded (Session.with_associations preloads them).
  def semi_prive_confirmed?
    record.semi_prive_group.present? && record.semi_prive_group.sessions.any?(&:confirmed?)
  end
end
