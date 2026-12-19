class CreateSshKeys < ActiveRecord::Migration[8.1]
  include Masks::Server::Tenancy::Migration

  def up
    create_table :ssh_keys do |t|
      t.references :tenant, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :actor, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.text :public_key, null: false
      t.string :fingerprint, null: false
      t.datetime :created_at, null: false
    end

    add_index :ssh_keys, %i[tenant_id actor_id fingerprint], unique: true
    enable_row_level_security(:ssh_keys)
  end

  def down
    disable_row_level_security(:ssh_keys)
    drop_table :ssh_keys
  end
end
