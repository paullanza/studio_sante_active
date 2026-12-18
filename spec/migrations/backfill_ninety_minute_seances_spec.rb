require "rails_helper"
require Rails.root.join("db/migrate/20261218025740_change_service_definition_paid_sessions_to_float")
require Rails.root.join("db/migrate/20261218025741_backfill_ninety_minute_seances")

# The data migration for 1690 (ENG-240), against séances logged as 1 h or
# 30 min. 1690 starts on a whole allocation, as before the migration, so the
# models accept those séances.
RSpec.describe BackfillNinetyMinuteSeances do
  let(:definition) { create(:service_definition, service_id: 1690, paid_sessions: 5, free_sessions: 0) }
  let(:service) { create(:fliip_service, service_definition: definition, service_id: 1690) }
  let(:other) { create(:fliip_service) }

  def up
    ActiveRecord::Migration.suppress_messages { described_class.new.migrate(:up) }
  end

  it "sets 1690's séances allocation to 1.5 and its séances to 1 h 30, and nothing else" do
    one_hour = create(:session, fliip_service: service, duration: 1.0, occurred_at: 2.days.ago)
    half = create(:session, fliip_service: service, duration: 1.0, occurred_at: 1.day.ago).tap { |s| s.update_columns(duration: 0.5) }
    elsewhere = create(:session, fliip_service: other, duration: 1.0)

    up

    expect(definition.reload.paid_sessions).to eq(1.5)
    expect([ one_hour, half, elsewhere ].map { |s| s.reload.duration }).to eq([ 1.5, 1.5, 1.0 ])
    expect(other.service_definition.reload.paid_sessions).to eq(10)
  end

  it "changes nothing when run again" do
    seance = create(:session, fliip_service: service, duration: 1.0)
    up
    up

    expect(definition.reload.paid_sessions).to eq(1.5)
    expect(seance.reload.duration).to eq(1.5)
  end
end

RSpec.describe ChangeServiceDefinitionPaidSessionsToFloat do
  after do
    ActiveRecord::Migration.suppress_messages { described_class.new.migrate(:up) }
    ServiceDefinition.reset_column_information
  end

  it "rounds a half count down when rolled back" do
    definition = create(:service_definition, paid_sessions: 1.5)

    ActiveRecord::Migration.suppress_messages { described_class.new.migrate(:down) }

    value = ActiveRecord::Base.connection.select_value("SELECT paid_sessions FROM service_definitions WHERE id = #{definition.id}")
    expect(value).to eq(1)
  end
end
