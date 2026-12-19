class CreateProfileFields < ActiveRecord::Migration[8.1]
  include Masks::Server::Tenancy::Migration

  def up
    create_table :profile_fields do |t|
      t.references :tenant, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :key, null: false
      t.string :name, null: false
      t.string :description
      t.boolean :multiple, null: false, default: false
      t.boolean :self_service, null: false, default: false
      t.timestamps
    end

    add_index :profile_fields, %i[tenant_id key], unique: true
    enable_row_level_security(:profile_fields)

    add_column :actors, :profile_values, :jsonb, null: false, default: {}
    add_column :clients, :released_fields, :jsonb, null: false, default: {}
  end

  def down
    remove_column :clients, :released_fields
    remove_column :actors, :profile_values

    disable_row_level_security(:profile_fields)
    drop_table :profile_fields
  end
end
