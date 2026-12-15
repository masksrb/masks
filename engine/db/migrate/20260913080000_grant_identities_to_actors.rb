class GrantIdentitiesToActors < ActiveRecord::Migration[8.1]
  include Masks::Server::Tenancy::Migration

  def up
    return unless postgres?

    execute <<~SQL
      UPDATE actors
         SET scopes = btrim(scopes || ' identities')
       WHERE ' ' || scopes || ' ' LIKE '% openid %'
         AND ' ' || scopes || ' ' NOT LIKE '% identities %'
    SQL
  end

  def down
    return unless postgres?

    execute "UPDATE actors SET scopes = btrim(regexp_replace(' ' || scopes || ' ', ' identities ', ' '))"
  end
end
