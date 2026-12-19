# Development only (db/seeds.rb loads it in development, never on Render):
# hours corrections (« Ajustements », ENG-228) on c@c.c's timesheets, one
# timesheet per state, after db/seeds/timesheet_statuses.rb has moved the
# past periods on. Timesheets are picked by status, not by date, so this
# follows however many past periods development keeps:
# - the current one (Ouverte): one by c@c.c (CEG, not logged) and one by
#   a@a.a on a computed column (logged);
# - the newest Fermée or Vérifiée one: one by a@a.a, logged;
# - the newest Transmise one: one by f@f.f (super admin) with a reason,
#   shown at the top of that timesheet.
# A state with no timesheet is skipped. Written through
# TimesheetCorrection#add, so they follow the same rules. Idempotent: a
# timesheet that already has corrections is left alone. Remove with:
#   TimesheetCorrection.delete_all
#   TimesheetLogEntry.where(kind: TimesheetLogEntry::CORRECTION_KINDS).delete_all
module TimesheetCorrectionsSeed
  OWNER = "c@c.c".freeze

  # [which timesheet, author, column, hours, days before the period, note,
  #  reason (Transmise only)]
  CORRECTIONS = [
    [ :current, "c@c.c", "ceg", "1.5", 9, "Cours de CEG du jeudi oublié sur l'ancienne feuille.", nil ],
    [ :current, "a@a.a", "prive_present", "1", 3, "Séance avec un client non enregistrée à temps, vue avec Alex.", nil ],
    [ :checked, "a@a.a", "semi_present", "1", 4, "Semi-privé du mercredi enregistré en retard.", nil ],
    [ :transmitted, "f@f.f", "ceg", "6", 10, "Semaine de CEG oubliée : six cours de 1 h.",
      "Oubli constaté après la transmission, confirmé avec la direction." ]
  ].freeze

  module_function

  def run
    owner = User.find_by(email: OWNER)
    return puts("Timesheet corrections seed: no #{OWNER}") unless owner

    CORRECTIONS.group_by(&:first).each do |which, rows|
      timesheet = pick(owner, which)
      next puts("Timesheet corrections seed: no #{which} timesheet for #{OWNER}, skipped") unless timesheet
      next puts("Timesheet corrections seed: already there for #{timesheet.period.label}") if timesheet.corrections.exists?

      added = rows.count { |row| add(timesheet, *row.drop(1)) }
      puts "Timesheet corrections seed: #{added} on #{OWNER}'s #{timesheet.status_label} timesheet for #{timesheet.period.label}"
    end
  end

  # The owner's timesheet for `which`: the current one, or the newest past
  # one in that status among the kept periods (older rows left by an earlier
  # first kept period don't show, so they don't count).
  def pick(owner, which)
    return Timesheet.for(owner, Timesheet.default_period) if which == :current

    statuses = which == :transmitted ? %i[transmise] : %i[fermee verifiee]
    Timesheet.where(user: owner, status: statuses).where(starts_on: PayPeriod::FIRST_KEPT...Timesheet.default_period.starts_on)
             .order(starts_on: :desc).first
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
