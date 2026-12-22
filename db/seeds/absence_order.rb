# Development only (db/seeds.rb loads it last in development, never on
# Render): the other seeds insert their séances directly, past Session's
# callbacks, so their absences don't follow the rule that a service's absences
# are used first and only then does a missed séance become a -24h. This sorts
# them out by date on every service that has seeded séances, whichever file
# wrote them. Idempotent, and it also repairs a database seeded before it
# existed. Hours don't move: a timesheet counts an Absence and a -24h alike.
module AbsenceOrderSeed
  module_function

  def run
    seeded = Session.where("note LIKE ?", "[seed%")
    changed = FliipService.where(id: seeded.select(:fliip_service_id)).includes(:service_definition).sum { |service| sort(service) }
    puts "Absence order seed: #{changed} séances changed between Absence and -24h"
  end

  # Returns how many séances changed.
  def sort(service)
    left = service.free_allowed_total.to_f - service.service_usage_adjustments.free_used.sum(:amount)
    service.sessions.where(present: [ false, nil ]).order(:occurred_at, :id).count do |session|
      type = left >= session.duration ? "free" : "paid"
      left -= session.duration if type == "free"
      session.update_columns(session_type: type) if session.session_type != type
    end
  end
end

AbsenceOrderSeed.run
