class AddManageRolesToClients < ActiveRecord::Migration[8.1]
  def change
    add_column :clients, :manage_roles, :string
    add_reference :events, :by_client, foreign_key: { to_table: :clients, on_delete: :nullify }, index: true
  end
end
