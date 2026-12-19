class WidenStringsOnMysql < ActiveRecord::Migration[8.1]
  INDEXED_LIMIT = 700
  INDEXED = {
    clients: %i[client_id saml_entity_id],
    connections: %i[subject],
    namespaces: %i[resource],
    passkeys: %i[external_id],
    saml_participations: %i[name_id],
    subjects: %i[sector]
  }.freeze

  def up
    return unless Masks::Server::MySQL.mysql?(connection)

    Masks::Server::MySQL.narrow_columns(connection).each do |table, names|
      change_table(table, bulk: true) { |held| names.each { |name| held.change name, :text } }
    end

    INDEXED.each do |table, names|
      change_table(table, bulk: true) { |held| names.each { |name| held.change name, :string, limit: INDEXED_LIMIT } }
    end
  end

  def down
  end
end
