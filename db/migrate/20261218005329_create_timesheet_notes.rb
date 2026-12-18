# Day notes on a timesheet (ENG-81): several per day, each with its author
# and, once edited, who last edited it and when.
class CreateTimesheetNotes < ActiveRecord::Migration[8.1]
  def change
    create_table :timesheet_notes do |t|
      t.references :timesheet, null: false, foreign_key: true, index: false
      t.references :author, null: false, foreign_key: { to_table: :users }
      t.date :day, null: false
      t.text :body, null: false
      t.references :editor, foreign_key: { to_table: :users }
      t.datetime :edited_at

      t.timestamps
    end
    add_index :timesheet_notes, %i[timesheet_id day]
  end
end
