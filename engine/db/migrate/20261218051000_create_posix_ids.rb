class CreatePosixIds < ActiveRecord::Migration[8.1]
  include Masks::Server::Tenancy::Migration

  def up
    create_table :posix_ids do |t|
      t.references :tenant, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :actor, foreign_key: { on_delete: :nullify }
      t.references :group, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.bigint :number, null: false
      t.boolean :allocated, null: false, default: false
      t.datetime :created_at, null: false
    end

    add_index :posix_ids, %i[tenant_id kind number], unique: true
    enable_row_level_security(:posix_ids)

    add_column :actors, :uid_number, :bigint
    add_column :actors, :gid_number, :bigint
    add_column :actors, :home_directory, :string
    add_column :actors, :login_shell, :string
    add_column :groups, :gid_number, :bigint

    add_index :actors, %i[tenant_id uid_number], unique: true
    add_index :groups, %i[tenant_id gid_number], unique: true
  end

  def down
    remove_index :groups, %i[tenant_id gid_number]
    remove_index :actors, %i[tenant_id uid_number]
    remove_column :groups, :gid_number
    remove_column :actors, :login_shell
    remove_column :actors, :home_directory
    remove_column :actors, :gid_number
    remove_column :actors, :uid_number

    disable_row_level_security(:posix_ids)
    drop_table :posix_ids
  end
end
