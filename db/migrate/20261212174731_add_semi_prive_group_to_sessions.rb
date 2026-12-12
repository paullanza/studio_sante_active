# A semi-privé's séances point to their group (ENG-181). Nullable: séances
# outside a semi-privé, and semi-privé séances logged before groups existed,
# have none. The index is built concurrently so the sessions table stays
# writable; the foreign key is added unvalidated (every row is null) and
# validated after, without blocking writes.
class AddSemiPriveGroupToSessions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_reference :sessions, :semi_prive_group, index: { algorithm: :concurrently }
    add_foreign_key :sessions, :semi_prive_groups, validate: false
    validate_foreign_key :sessions, :semi_prive_groups
  end

  def down
    remove_reference :sessions, :semi_prive_group, foreign_key: true, index: true
  end
end
