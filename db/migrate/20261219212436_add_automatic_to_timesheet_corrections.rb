# Automatic hours corrections (ENG-229, ADR 0004): a séance or consultation
# logged, changed or deleted after its timesheet became Transmise.
# - transmitted_timesheet: the Transmise timesheet whose hours it makes up
#   for (set only on automatic corrections, which have no author);
# - source: what caused it, a séance, a consultation or a semi-privé group.
#   No foreign key: the correction keeps the link's type and id after the
#   séance is deleted.
# The table is new (ENG-228) and small, so these lock nothing for long.
class AddAutomaticToTimesheetCorrections < ActiveRecord::Migration[8.1]
  def change
    add_reference :timesheet_corrections, :transmitted_timesheet, foreign_key: { to_table: :timesheets }, index: false
    add_reference :timesheet_corrections, :source, polymorphic: true, index: true
    add_index :timesheet_corrections, %i[transmitted_timesheet_id worked_on],
              name: "index_timesheet_corrections_on_transmitted_day"
  end
end
