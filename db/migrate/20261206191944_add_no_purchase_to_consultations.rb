class AddNoPurchaseToConsultations < ActiveRecord::Migration[8.1]
  def change
    add_column :consultations, :no_purchase_at, :datetime
    add_reference :consultations, :no_purchase_by, null: true, index: true, foreign_key: { to_table: :users }
  end
end
