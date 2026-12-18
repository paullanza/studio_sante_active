# An allocation's séances can be a multiple of 0.5 (ENG-240): 1690 is one
# 90-minute séance, 1.5. A float like sessions.duration, which it is compared
# with; 0.5 steps are exact. The table is small: no lock concern.
# Rolling back rounds a half count down (1.5 → 1).
class ChangeServiceDefinitionPaidSessionsToFloat < ActiveRecord::Migration[8.1]
  def up
    change_column :service_definitions, :paid_sessions, :float
  end

  def down
    change_column :service_definitions, :paid_sessions, :integer, using: "floor(paid_sessions)::integer"
  end
end
