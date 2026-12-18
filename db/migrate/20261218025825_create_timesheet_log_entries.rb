# The timesheet log (ENG-82): one entry per change someone makes to another
# person's timesheet (entered hours, notes), with what it was before and
# after. ENG-83 adds status changes, some made by the app itself, so the
# author is optional.
class CreateTimesheetLogEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :timesheet_log_entries do |t|
      t.references :timesheet, null: false, foreign_key: true, index: false
      t.references :author, foreign_key: { to_table: :users }
      t.string :kind, null: false
      t.date :day
      t.string :column
      t.text :before
      t.text :after

      t.timestamps
    end
    add_index :timesheet_log_entries, %i[timesheet_id created_at]
  end
end
