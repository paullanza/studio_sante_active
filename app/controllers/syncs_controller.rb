# « Synchronisation Fliip » (admins): the state of the hourly and nightly
# sync jobs, and a guarded button that starts a full sync now.
class SyncsController < ApplicationController
  before_action :authenticate_user!
  layout "studio"

  def show
    authorize :sync, :show?

    @entries = SyncStatus.call
    @full_sync_pending = @entries.find { |e| e.job_class == "FliipFullSyncJob" }&.state.present?
  end

  # Runs in the background. Refused while a full sync runs or waits, so a
  # double tap can't queue a second one behind it.
  def create
    authorize :sync, :create?

    if SyncStatus.new("FliipFullSyncJob").entry.state
      redirect_to sync_path, alert: "Une synchronisation complète est déjà en cours ou en attente."
    else
      FliipFullSyncJob.perform_later
      redirect_to sync_path, notice: "Synchronisation Fliip lancée en arrière-plan."
    end
  end
end
