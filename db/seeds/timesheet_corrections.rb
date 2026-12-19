# Development only (db/seeds.rb loads it in development, never on Render):
# hours corrections (« Ajustements », ENG-228) on c@c.c's timesheets, one
# timesheet per state, after db/seeds/timesheet_statuses.rb has moved the
# past periods on:
# - the current period (Ouverte): one by c@c.c (CEG, not logged) and one by
#   a@a.a on a computed column (logged);
# - two periods back (Vérifiée): one by a@a.a, logged;
# - three periods back (Transmise): one by f@f.f (super admin) with a reason,
#   shown at the top of that timesheet.
# Written through TimesheetCorrection#add, so they follow the same rules.
# Idempotent: a timesheet that already has corrections is left alone. Remove
# with:
#   TimesheetCorrection.delete_all
#   TimesheetLogEntry.where(kind: TimesheetLogEntry::CORRECTION_KINDS).delete_all
module TimesheetCorrectionsSeed
  OWNER = "c@c.c".freeze

  # [periods back (0 = current), author, column, hours, days before the
  #  period, note, reason (Transmise only)]
  CORRECTIONS = [
    [ 0, "c@c.c", "ceg", "1.5", 9, "Cours de CEG du jeudi oublié sur l'ancienne feuille.", nil ],
    [ 0, "a@a.a", "prive_present", "1", 3, "Séance avec un client non enregistrée à temps, vue avec Alex.", nil ],
    [ 2, "a@a.a", "semi_present", "1", 4, "Semi-privé du mercredi enregistré en retard.", nil ],
    [ 3, "f@f.f", "ceg", "6", 10, "Semaine de CEG oubliée : six cours de 1 h.",
      "Oubli constaté après la transmission, confirmé avec la direction." ]
  ].freeze

  module_function

  def run
    owner = User.find_by(email: OWNER)
    return puts("Timesheet corrections seed: no #{OWNER}") unless owner

    periods = Timesheet.periods
    CORRECTIONS.group_by(&:first).each do |age, rows|
      period = periods[age]
      next puts("Timesheet corrections seed: no period #{age} back") unless period

      timesheet = Timesheet.for(owner, period)
      next puts("Timesheet corrections seed: already there for #{period.label}") if timesheet.corrections.exists?

      added = rows.count { |row| add(timesheet, *row.drop(1)) }
      puts "Timesheet corrections seed: #{added} on #{OWNER}'s #{timesheet.status_label} timesheet for #{period.label}"
    end
  end

  def add(timesheet, email, column, hours, days_before, note, reason)
    author = User.find_by(email: email)
    return false unless author

    correction = timesheet.corrections.build(author: author, column: column, hours: hours,
                                             worked_on: timesheet.starts_on - days_before, note: note)
    correction.add(by: author, reason: reason) || puts("  refused: #{correction.errors.full_messages.to_sentence}")
  end
end

TimesheetCorrectionsSeed.run
