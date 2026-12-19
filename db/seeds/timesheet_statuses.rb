# Development only (db/seeds.rb loads it in development, never on Render):
# timesheet statuses (ENG-83) on the period « Feuilles de temps » opens on,
# one of each to click through: c@c.c (employee) and a@a.a (admin) stay
# Ouverte, d@d.d (employee) is Fermée, e@e.e (employee) Vérifiée and b@b.b
# (manager) Transmise, with its computed hours saved. They are moved on
# through the model's transitions, ahead of the clock (the period may not
# have started), each logged. Idempotent: a timesheet that already has a
# status change is left alone. Undo with:
#   ts = Timesheet.joins(:user).where(users: { email: %w[b@b.b d@d.d e@e.e] })
#   TimesheetLogEntry.where(timesheet: ts, kind: "status").delete_all
#   TimesheetSavedFigure.where(timesheet: ts).delete_all
#   ts.update_all(status: 0, transmitted_at: nil)
module TimesheetStatusesSeed
  # email => the status it ends in
  STATUSES = { "d@d.d" => :fermee, "e@e.e" => :verifiee, "b@b.b" => :transmise }.freeze
  ADMIN = "a@a.a".freeze

  module_function

  def run
    admin = User.find_by(email: ADMIN)
    return puts("Timesheet statuses seed: no #{ADMIN}") unless admin

    period = Timesheet.default_period
    done = STATUSES.filter_map do |email, status|
      user = User.find_by(email: email)
      next unless user

      timesheet = Timesheet.for(user, period)
      next if timesheet.log_entries.exists?(kind: "status")

      timesheet.close!(now: timesheet.closes_at)
      timesheet.verify!(by: admin) if status == :verifiee
      timesheet.transmit!(by: admin) if status == :transmise
      "#{email} #{timesheet.reload.status_label}"
    end
    puts done.any? ? "Timesheet statuses seed: #{done.join(', ')} in #{period.label}" : "Timesheet statuses seed: already there"
  end
end

TimesheetStatusesSeed.run
