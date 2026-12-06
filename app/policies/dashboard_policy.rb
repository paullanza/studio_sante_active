# frozen_string_literal: true

# Headless policy for the dashboard (authorize :dashboard). Everyone signed in
# has one; what it shows grows with the role.
class DashboardPolicy < ApplicationPolicy
  def show?
    user.present?
  end

  # Every trainer's services, the team's totals and a card per staff member.
  def team?
    manager_or_above?
  end

  # Confirmations, allocations « à définir », consultations to link, import.
  def administration?
    admin_or_above?
  end
end
