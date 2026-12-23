# A consultation lasts 1 h or 30 min, like a séance (sessions.duration). Rows
# logged before the choice existed were all paid 1 h, the default.
class AddDurationToConsultations < ActiveRecord::Migration[8.1]
  def change
    add_column :consultations, :duration, :float, null: false, default: 1.0
  end
end
