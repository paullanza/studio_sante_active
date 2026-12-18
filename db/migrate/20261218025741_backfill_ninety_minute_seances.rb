# Allocation 1690 is one 90-minute séance (ENG-240): its séances allocation
# becomes 1.5, and every séance already logged on a 1690 service lasts 1.5
# (they were logged as 1 h or 30 min, the only choices then; their durations
# were never paid hours). Idempotent: running it again changes nothing.
# Rolling back leaves the values: the previous migration's rollback rounds
# the allocation down to 1, and the séances keep 1.5.
class BackfillNinetyMinuteSeances < ActiveRecord::Migration[8.1]
  SERVICE_ID = 1690
  NINETY_MINUTES = 1.5

  class MigrationServiceDefinition < ActiveRecord::Base
    self.table_name = "service_definitions"
  end

  class MigrationFliipService < ActiveRecord::Base
    self.table_name = "fliip_services"
  end

  class MigrationSession < ActiveRecord::Base
    self.table_name = "sessions"
  end

  def up
    MigrationServiceDefinition.reset_column_information

    MigrationServiceDefinition.where(service_id: SERVICE_ID).update_all(paid_sessions: NINETY_MINUTES, updated_at: Time.current)

    services = MigrationFliipService.where(service_id: SERVICE_ID).select(:id)
    MigrationSession.where(fliip_service_id: services).update_all(duration: NINETY_MINUTES, updated_at: Time.current)
  end

  def down
    # Nothing to undo (see above).
  end
end
