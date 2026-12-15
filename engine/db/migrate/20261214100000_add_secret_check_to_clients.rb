class AddSecretCheckToClients < ActiveRecord::Migration[8.1]
  def change
    add_column :clients, :secret_check, :string
  end
end
