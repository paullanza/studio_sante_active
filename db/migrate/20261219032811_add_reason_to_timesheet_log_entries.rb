class AddReasonToTimesheetLogEntries < ActiveRecord::Migration[8.1]
  def change
    add_column :timesheet_log_entries, :reason, :text
  end
end
