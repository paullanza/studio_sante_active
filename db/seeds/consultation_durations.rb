# Development only (db/seeds.rb loads it in development, never on Render): a
# 30-minute consultation for c@c.c in the current pay period, unconfirmed, so
# it shows on « Confirmations » as a@a.a and on c@c.c's timesheet. Goes after
# db/seeds/timesheet.rb, whose helper it uses. Idempotent: written once per
# pay period. Remove with:
#   Consultation.where(note: "[seed 30 minutes]").delete_all
module ConsultationDurationsSeed
  SEED_NOTE = "[seed 30 minutes]".freeze

  module_function

  def run
    period = PayPeriod.current
    trainer = User.find_by(email: "c@c.c")
    return puts("Consultation durations seed: skipped, no c@c.c") if trainer.nil?
    return puts("Consultation durations seed: already there for #{period.label}") if Consultation.in_period(period).exists?(note: SEED_NOTE)

    Consultation.create!(user: trainer, first_name: "Camille", last_name: "Demers", phone_number: "5145550230", present: true,
                         duration: 0.5, occurred_at: TimesheetSeed.at(period, 1, 13), confirmed: false, note: SEED_NOTE)
    puts "Consultation durations seed: a 30-minute consultation for c@c.c in #{period.label}"
  end
end

ConsultationDurationsSeed.run
