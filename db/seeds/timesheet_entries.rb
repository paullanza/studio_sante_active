# Development only (db/seeds.rb loads it in development, never on Render):
# entered hours (Admin, CEG, Comptoir, Dossiers) on c@c.c's (employee)
# « Feuille de temps » for the period it opens on. Only days up to today can
# take hours, so before a period's first day nothing is written; a later run
# fills the days that have happened by then. Written once per timesheet: a
# timesheet that already has entered hours is left alone, so hours typed in
# the app stay. Remove with:
#   TimesheetEntry.joins(timesheet: :user).where(users: { email: "c@c.c" }).delete_all
module TimesheetEntriesSeed
  TRAINER = "c@c.c".freeze

  # [day of the period (0–13), column, hours]
  ENTRIES = [
    [ 0, :admin, "0,5" ],
    [ 1, :dossiers, "0,25" ],
    [ 1, :comptoir, "3" ],
    [ 2, :ceg, "1,1" ],
    [ 3, :admin, "1" ],
    [ 3, :dossiers, "0,5" ],
    [ 5, :comptoir, "4,5" ],
    [ 8, :ceg, "1,1" ],
    [ 9, :dossiers, "0,75" ],
    [ 10, :admin, "2" ]
  ].freeze

  module_function

  def run
    user = User.find_by(email: TRAINER)
    return puts("Timesheet entries seed: no #{TRAINER}") unless user

    timesheet = Timesheet.for(user, Timesheet.default_period)
    return puts("Timesheet entries seed: already there") if timesheet.entries.exists?

    saved = ENTRIES.filter_map do |offset, column, hours|
      day = timesheet.starts_on + offset
      next unless timesheet.enterable_day?(day)

      timesheet.enter_hours(worked_on: day, column: column, hours: hours)
    end
    puts "Timesheet entries seed: #{saved.count(&:persisted?)} entered hours for #{TRAINER} in #{timesheet.period.label}"
  end
end

TimesheetEntriesSeed.run
