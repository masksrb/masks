class GrantIdentitiesToActorsInEveryTenant < ActiveRecord::Migration[8.1]
  include Masks::Server::Tenancy::Migration

  def up
    return unless postgres?

    across_tenants(:actors) do
      execute <<~SQL
        UPDATE actors
           SET scopes = btrim(scopes || ' identities')
         WHERE ' ' || scopes || ' ' LIKE '% openid %'
           AND ' ' || scopes || ' ' NOT LIKE '% identities %'
      SQL
    end
  end

  def down
  end
end
