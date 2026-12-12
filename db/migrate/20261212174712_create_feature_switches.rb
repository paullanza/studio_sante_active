# Feature switches (« Feature switches » in the Timesheet project): a name and
# when it was turned on. A missing row, or one with no enabled_at, is off.
class CreateFeatureSwitches < ActiveRecord::Migration[8.1]
  def change
    create_table :feature_switches do |t|
      t.string :name, null: false
      t.datetime :enabled_at

      t.timestamps
    end
    add_index :feature_switches, :name, unique: true
  end
end
