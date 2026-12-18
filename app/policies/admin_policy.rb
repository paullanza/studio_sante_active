# frozen_string_literal: true

# Headless policy for the admin-only Confirmations page (authorize :admin).
# One method per action, all admin and super admin only. Admins confirm their
# own séances too: whoever does payroll also gives séances.
class AdminPolicy < ApplicationPolicy
  # Confirmations: the period's séances and consultations to confirm
  # (ConfirmationsController#index).
  def confirmations?
    admin_or_above?
  end

  # « Confirmer (N) » (ConfirmationsController#confirm).
  def confirm?
    admin_or_above?
  end
end
