# frozen_string_literal: true

# Headless policy for the admin-only Confirmations pages (authorize :admin).
# One method per action, all admin and super admin only.
class AdminPolicy < ApplicationPolicy
  # Confirmations, séances tab (ConfirmationsController).
  def session_confirmations?
    admin_or_above?
  end

  def confirm_sessions?
    admin_or_above?
  end

  # Confirmations, consultations tab (ConfirmationsController).
  def consultation_confirmations?
    admin_or_above?
  end

  def confirm_consultations?
    admin_or_above?
  end
end
