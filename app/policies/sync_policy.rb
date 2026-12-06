# frozen_string_literal: true

# Headless policy for the Fliip sync (authorize :sync): the « Synchronisation
# Fliip » page, starting a full import, and Mission Control at /jobs.
class SyncPolicy < ApplicationPolicy
  def show?
    admin_or_above?
  end

  def create?
    admin_or_above?
  end

  # Mission Control (MissionControlBaseController).
  def jobs?
    admin_or_above?
  end
end
