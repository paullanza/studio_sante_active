class CreateSemiPriveGroups < ActiveRecord::Migration[8.1]
  def change
    create_table :semi_prive_groups do |t|
      t.timestamps
    end
  end
end
