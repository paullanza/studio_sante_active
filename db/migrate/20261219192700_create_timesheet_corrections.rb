# Hours corrections (ENG-228, ADR 0004): hours added to or taken off the
# timesheet where they are paid, for a day worked in an earlier period, with
# a note. The author is nullable so automatic corrections (ENG-229, no
# author: « Automatique ») fit the same table.
class CreateTimesheetCorrections < ActiveRecord::Migration[8.1]
  def change
    create_table :timesheet_corrections do |t|
      t.references :timesheet, null: false, foreign_key: true
      t.references :author, foreign_key: { to_table: :users }
      t.date :worked_on, null: false
      t.string :column, null: false
      t.decimal :hours, precision: 5, scale: 2, null: false
      t.text :note, null: false

      t.timestamps
    end
  end
end
