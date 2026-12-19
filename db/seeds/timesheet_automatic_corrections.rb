# Development only (db/seeds.rb loads it in development, never on Render):
# automatic hours corrections (ENG-229, ADR 0004) on c@c.c's current
# timesheet. Logs, after the fact, one séance and one consultation on the
# second day of c@c.c's newest Transmise timesheet, through the models, so
# their after-commit trigger makes the corrections exactly as a late séance
# would. Needs the `timesheet_corrections` switch, which db/seeds/timesheet.rb
# turns on, and runs after db/seeds/timesheet_statuses.rb has transmitted the
# past periods. The séance skips the booking checks (a past day falls outside
# some services' window), like the other timesheet seeds.
#
# Idempotent: skipped while c@c.c's timesheets already hold an automatic
# correction. Remove with:
#   TimesheetCorrection.where.not(transmitted_timesheet_id: nil).delete_all
#   Session.where(note: "[seed late séance]").delete_all
#   Consultation.where(note: "[seed late séance]").delete_all
module TimesheetAutomaticCorrectionsSeed
  OWNER = "c@c.c".freeze
  SEED_NOTE = "[seed late séance]".freeze

  module_function

  def run
    owner = User.find_by(email: OWNER)
    return puts("Automatic corrections seed: no #{OWNER}") unless owner
    if TimesheetCorrection.where(timesheet: Timesheet.where(user: owner)).where.not(transmitted_timesheet_id: nil).exists?
      return puts("Automatic corrections seed: already there for #{OWNER}")
    end

    transmitted = Timesheet.where(user: owner, status: :transmise).where(starts_on: PayPeriod::FIRST_KEPT...).order(starts_on: :desc).first
    return puts("Automatic corrections seed: no Transmise timesheet for #{OWNER}") unless transmitted

    service = TimesheetSeed.pick_services[:entrainement_prive]
    return puts("Automatic corrections seed: no live Entraînement privé service") unless service

    day = transmitted.starts_on + 1
    log_seance(owner, service, Time.zone.local(day.year, day.month, day.day, 19, 0))
    log_consultation(owner, Time.zone.local(day.year, day.month, day.day, 20, 0))

    made = TimesheetCorrection.where(transmitted_timesheet: transmitted).count
    puts "Automatic corrections seed: #{made} on #{OWNER}'s current timesheet, for #{transmitted.period.label}"
  end

  def log_seance(owner, service, at)
    Session.new(user: owner, created_by: owner, fliip_service: service, fliip_user_id: service.fliip_user_id,
                occurred_at: at, duration: 1.0, present: true, session_type: "paid", confirmed: false, note: SEED_NOTE)
           .save!(validate: false)
  end

  def log_consultation(owner, at)
    Consultation.create!(user: owner, created_by: owner, first_name: "Noémie", last_name: "Pelletier",
                         phone_number: "5145550199", present: true, occurred_at: at, note: SEED_NOTE)
  end
end

TimesheetAutomaticCorrectionsSeed.run
