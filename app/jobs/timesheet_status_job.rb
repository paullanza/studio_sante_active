# Hourly (config/recurring.yml, America/Toronto): moves timesheets on by
# the clock. Every Ouverte timesheet whose Monday 00:00 has passed becomes
# Fermée (created first for anyone on that period's list who has none), and
# every one not yet Transmise whose Tuesday 16:00 has passed becomes
# Transmise, its computed hours saved. The rules live on Timesheet
# (.close_due!, .transmit_due!); both are idempotent, so a missed run
# catches up on the next.
#
# Does nothing while the `timesheet_transmission` feature switch is off, so
# reviewing the slice in production can't close or transmit real timesheets.
class TimesheetStatusJob < ApplicationJob
  queue_as :default
  # One run at a time: a slow run and the next hour's never overlap.
  limits_concurrency key: "timesheet_status", duration: 1.hour

  def perform
    return unless FeatureSwitch.on?(:timesheet_transmission)

    now = Time.current
    closed = Timesheet.close_due!(now: now)
    transmitted = Timesheet.transmit_due!(now: now)
    Rails.logger.info("TimesheetStatusJob: #{closed} fermée(s), #{transmitted} transmise(s)")
  end
end
