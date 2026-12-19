class AddPasskeyRules < ActiveRecord::Migration[8.1]
  def change
    add_column :authenticators, :attestation_roots, :jsonb, null: false, default: []
    add_column :passkeys, :attested, :boolean, null: false, default: false
    add_column :sessions, :passkey_id, :bigint

    add_column :sign_in_policies, :passkey_attestation, :boolean, null: false, default: false
    add_column :sign_in_policies, :passkey_models, :jsonb, null: false, default: []
    add_column :sign_in_policies, :refuse_compromised_passkeys, :boolean, null: false, default: false
  end
end
