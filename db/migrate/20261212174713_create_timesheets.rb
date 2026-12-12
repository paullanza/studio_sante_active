# One timesheet per staff member per pay period (GLOSSARY.md « Timesheet »),
# keyed by the period's first day (a Sunday).
class CreateTimesheets < ActiveRecord::Migration[8.1]
  def change
    create_table :timesheets do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.date :starts_on, null: false

      t.timestamps
    end
    add_index :timesheets, %i[user_id starts_on], unique: true
  end
end
