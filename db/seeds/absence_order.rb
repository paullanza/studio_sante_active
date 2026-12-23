# Development only (db/seeds.rb loads it last in development, never on
# Render): the other seeds insert their séances directly, past Session's
# callbacks, so their absences don't follow the rule that a service's absences
# are used first and only then does a missed séance become a -24h. This sorts
# them out (FliipService#sort_absences!) on every service that has seeded
# séances, whichever file wrote them. Idempotent, and it also repairs a
# database seeded before it existed.
module AbsenceOrderSeed
  module_function

  def run
    seeded = Session.where("note LIKE ?", SeedSupport::SEED_NOTES)
    services = FliipService.where(id: seeded.select(:fliip_service_id)).to_a
    changed = SeedSupport.map_with_progress(services, &:sort_absences!).sum
    SeedSupport.note "#{changed} séances changed between Absence and -24h"
  end
end

SeedSupport.step("Absences in date order") { AbsenceOrderSeed.run }
