class AddAcceptsToSignInPolicies < ActiveRecord::Migration[8.1]
  def change
    add_column :sign_in_policies, :accepts, :jsonb, null: false, default: [ "session" ]
  end
end
