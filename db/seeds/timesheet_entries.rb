# Development only (db/seeds.rb loads it in development, never on Render):
# entered hours (Admin, CEG, Comptoir, Dossiers) on the dev staff accounts'
# « Feuille de temps » in every kept period, up to the one it opens on:
# ENTRIES for c@c.c (employee), a shorter set for the others. Past periods
# leave a few out, so they don't all look alike. Only days up to today can
# take hours, so in the current period a later run fills the days that have
# happened by then. Written once per timesheet: a timesheet that already has
# entered hours is left alone, so hours typed in the app stay. Remove with:
#   TimesheetEntry.joins(timesheet: :user).where(users: { email: TimesheetEntriesSeed::HOURS.keys }).delete_all
module TimesheetEntriesSeed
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

  OTHERS = [
    [ 1, :admin, "1" ],
    [ 3, :comptoir, "2,5" ],
    [ 8, :dossiers, "0,5" ],
    [ 11, :ceg, "1,1" ]
  ].freeze

  HOURS = { "c@c.c" => ENTRIES, "a@a.a" => OTHERS, "b@b.b" => OTHERS, "d@d.d" => OTHERS, "e@e.e" => OTHERS }.freeze

  module_function

  def run
    users = User.where(email: HOURS.keys).index_by(&:email)
    return SeedSupport.note("No dev accounts") if users.empty?

    Timesheet.periods.each_with_index do |period, age|
      counts = SeedSupport.map_with_progress(users.to_a) do |email, user|
        timesheet = Timesheet.for(user, period)
        next if timesheet.entries.exists?

        saved = HOURS.fetch(email).each_with_index.filter_map do |(offset, column, hours), i|
          day = timesheet.starts_on + offset
          next unless SeedSupport.keep?(i + user.id, age) && timesheet.enterable_day?(day)

          timesheet.enter_hours(worked_on: day, column: column, hours: hours)
        end
        "#{email} #{saved.count(&:persisted?)}"
      end.compact
      SeedSupport.note counts.any? ? "#{counts.join(', ')} entered hours in #{period.label}" : "Already there for #{period.label}"
    end
  end
end

SeedSupport.step("Entered hours") { TimesheetEntriesSeed.run }
