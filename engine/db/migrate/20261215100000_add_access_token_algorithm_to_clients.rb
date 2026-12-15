class AddAccessTokenAlgorithmToClients < ActiveRecord::Migration[8.1]
  def change
    add_column :clients, :access_token_signed_response_alg, :string
  end
end
