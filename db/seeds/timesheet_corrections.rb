# Development only (db/seeds.rb loads it in development, never on Render):
# hours corrections (ENG-228) on c@c.c's timesheet for the period « Feuille
# de temps » opens on: one c@c.c added (CEG), not logged, and one a@a.a
# (admin) added on a computed column, logged. Written through
# TimesheetCorrection#add, so they follow the same rules. Idempotent: written
# only while that timesheet has no corrections. Remove with:
#   Timesheet.find_by(user: User.find_by(email: "c@c.c"))&.corrections&.delete_all
module TimesheetCorrectionsSeed
  # [email of the author, column, hours, days before the period, note]
  CORRECTIONS = [
    [ "c@c.c", "ceg", "1.5", 9, "Cours de CEG du jeudi oublié sur l'ancienne feuille." ],
    [ "a@a.a", "prive_present", "1", 3, "Séance avec un client non enregistrée à temps, vue avec Alex." ]
  ].freeze

  module_function

  def run
    owner = User.find_by(email: "c@c.c")
    return puts("Timesheet corrections seed: no c@c.c") unless owner

    timesheet = Timesheet.for(owner, Timesheet.default_period)
    return puts("Timesheet corrections seed: already there") if timesheet.corrections.exists?

    added = CORRECTIONS.count do |email, column, hours, days_before, note|
      author = User.find_by(email: email)
      next false unless author

      correction = timesheet.corrections.build(author: author, column: column, hours: hours,
                                               worked_on: timesheet.starts_on - days_before, note: note)
      correction.add(by: author) || puts("  refused: #{correction.errors.full_messages.to_sentence}")
    end
    puts "Timesheet corrections seed: #{added} corrections on c@c.c's timesheet"
  end
end

TimesheetCorrectionsSeed.run
