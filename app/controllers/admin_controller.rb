class AdminController < ApplicationController
  before_action :authenticate_user!
  before_action :authorize_admin

  # Runs in the background; a sync already running makes it wait its turn.
  def import_clients
    FliipFullSyncJob.perform_later
    redirect_to dashboard_path, notice: "Synchronisation Fliip lancée en arrière-plan. Suivez-la dans Tâches (/jobs)."
  end

  private

  # The query is inferred from the action name.
  def authorize_admin
    authorize :admin
  end

  # Keeps the existing redirect and message for non-admins.
  def user_not_authorized
    redirect_to authenticated_root_path, alert: "Not authorized"
  end
end
