# Timesheet statuses (ENG-83): Ouverte (0), Fermée (1), Vérifiée (2),
# Transmise (3), and when it became Transmise. Every existing timesheet is
# Ouverte; the scheduled status job (TimesheetStatusJob) moves them on once
# `timesheet_transmission` is switched on. The timesheets table is small.
class AddStatusToTimesheets < ActiveRecord::Migration[8.1]
  def change
    add_column :timesheets, :status, :integer, default: 0, null: false
    add_column :timesheets, :transmitted_at, :datetime
    add_index :timesheets, %i[status starts_on]
  end
end
