# Entered hours (GLOSSARY.md « Entered hours »): what a staff member types on
# their timesheet, one row per day and entered column (Admin, CEG, Comptoir,
# Dossiers). A cell with no row reads 0.
class CreateTimesheetEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :timesheet_entries do |t|
      t.references :timesheet, null: false, foreign_key: true, index: false
      t.date :worked_on, null: false
      t.string :column, null: false
      t.decimal :hours, precision: 5, scale: 2, null: false

      t.timestamps
    end
    add_index :timesheet_entries, %i[timesheet_id worked_on column], unique: true, name: "index_timesheet_entries_on_day_and_column"
  end
end
