# « Synchronisation Fliip » (admins): the state of the hourly and nightly
# sync jobs, and a button that starts a full sync now.
class SyncsController < ApplicationController
  before_action :authenticate_user!
  layout "studio"

  def show
    authorize :sync, :show?

    @entries = SyncStatus.call
  end

  # Runs in the background; a sync already running makes it wait its turn.
  def create
    authorize :sync, :create?

    FliipFullSyncJob.perform_later
    redirect_to sync_path, notice: "Synchronisation Fliip lancée en arrière-plan."
  end
end
