# Saved figures (ENG-83, ADR 0004): a Transmise timesheet's computed hours,
# one row per day and computed column with hours, copied when it became
# Transmise. Automatic corrections (ENG-229) compare against them later.
class CreateTimesheetSavedFigures < ActiveRecord::Migration[8.1]
  def change
    create_table :timesheet_saved_figures do |t|
      t.references :timesheet, null: false, foreign_key: true, index: false
      t.date :worked_on, null: false
      t.string :column, null: false
      t.decimal :hours, precision: 6, scale: 2, null: false

      t.timestamps
    end
    add_index :timesheet_saved_figures, %i[timesheet_id worked_on column], unique: true,
                                                                        name: "index_timesheet_saved_figures_on_day_and_column"
  end
end
