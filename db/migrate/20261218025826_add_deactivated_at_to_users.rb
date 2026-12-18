# When a staff member was last deactivated (ENG-82), so a period's timesheets
# still list someone deactivated during it. Accounts deactivated before this
# column existed keep nil and count as inactive before any timesheet period.
class AddDeactivatedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :deactivated_at, :datetime
  end
end
