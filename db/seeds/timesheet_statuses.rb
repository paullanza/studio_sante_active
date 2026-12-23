# Development only (db/seeds.rb loads it in development, never on Render):
# timesheet statuses (ENG-83, ENG-242, ENG-244) by how old the period is:
# - the period the timesheet opens on (the current one) stays Ouverte;
# - the one before is Fermée, left for « Vérifier » to be clicked by hand;
# - every older one is Transmise, its computed hours saved: the oldest kept
#   period automatically on its Tuesday 16:00, the others by a@a.a on their
#   Monday, after verifying them.
# The oldest kept period is always Transmise, even while it is the one just
# before the current period (the day development's first periods start, only
# one has passed), so a Transmise timesheet is always there to open.
# Every timesheet of a past period moves on (Timesheet.for_staff_in), through
# the model's transitions, each logged at the time it would have happened.
# Then f@f.f (super admin) changes one day on c@c.c's oldest Transmise
# timesheet, with a reason.
#
# Idempotent: a timesheet only ever moves forward to its period's status, so
# a second run changes nothing, and a later run moves on the periods that
# have aged since. Undo with:
#   TimesheetLogEntry.where(kind: %w[status transmitted_change]).delete_all
#   TimesheetSavedFigure.delete_all
#   Timesheet.update_all(status: 0, transmitted_at: nil)
require "active_support/testing/time_helpers"

module TimesheetStatusesSeed
  ADMIN = "a@a.a".freeze
  SUPER_ADMIN = "f@f.f".freeze

  # [day of the period, column, hours, reason] for f@f.f's change.
  CHANGE = [ 2, :admin, "2", "Formation CEG oubliée, confirmée par courriel avec la direction." ].freeze

  # Moves the seed's clock for the logs and saved figures.
  CLOCK = Class.new { include ActiveSupport::Testing::TimeHelpers }.new

  module_function

  def run
    admin = User.find_by(email: ADMIN)
    return SeedSupport.note("No #{ADMIN}") unless admin

    periods = Timesheet.periods
    periods.each_with_index.drop(1).each do |period, age|
      oldest = age == periods.size - 1
      timesheets = Timesheet.for_staff_in(period).to_a
      moved = SeedSupport.map_with_progress(timesheets) { |timesheet| move_on(timesheet, age, oldest, admin) }.count(true)
      SeedSupport.note "#{moved} moved on in #{period.label} (#{Timesheet::STATUS_LABELS.fetch(target(age, oldest))})"
    end
    seed_change
  end

  # The status a past period `age` periods back ends in; `oldest` when it is
  # the first kept period.
  def target(age, oldest)
    age == 1 && !oldest ? "fermee" : "transmise"
  end

  # Forward only, so a second run, or a timesheet already further on, is left
  # alone. Returns whether it changed.
  def move_on(timesheet, age, oldest, admin)
    goal = target(age, oldest)
    return false if timesheet.transmise? || timesheet.status == goal
    return false if goal == "fermee" && !timesheet.ouverte?

    closes_at = timesheet.closes_at
    CLOCK.travel_to(closes_at) { timesheet.close!(now: closes_at) } if timesheet.ouverte?
    return true if goal == "fermee"

    if oldest
      transmits_at = timesheet.transmits_at
      CLOCK.travel_to(transmits_at) { timesheet.transmit!(now: transmits_at) }
    else
      CLOCK.travel_to(closes_at + 10.hours) { timesheet.verify!(by: admin) } if timesheet.fermee?
      CLOCK.travel_to(closes_at + 11.hours) { timesheet.transmit!(by: admin) }
    end
    true
  end

  # A super admin's change (ENG-230) on c@c.c's oldest Transmise timesheet.
  def seed_change
    super_admin = User.find_by(email: SUPER_ADMIN)
    owner = User.find_by(email: "c@c.c")
    timesheet = owner && Timesheet.where(user: owner, status: :transmise, starts_on: PayPeriod::FIRST_KEPT..).order(:starts_on).first
    return SeedSupport.note("Change by #{SUPER_ADMIN}: skipped, no #{SUPER_ADMIN}, c@c.c or Transmise timesheet") unless super_admin && timesheet
    return SeedSupport.note("Change by #{SUPER_ADMIN}: already there") if timesheet.log_entries.transmitted_changes.exists?

    offset, column, hours, reason = CHANGE
    change = timesheet.change_transmitted(worked_on: timesheet.starts_on + offset, column: column, hours: hours,
                                          reason: reason, by: super_admin)
    SeedSupport.note "#{change.persisted? ? 'A change' : change.errors.full_messages.join(', ')} " \
         "by #{SUPER_ADMIN} on c@c.c's timesheet for #{timesheet.period.label}"
  end
end

SeedSupport.step("Timesheet statuses") { TimesheetStatusesSeed.run }
