module Masks
  module Server
    require "test_helper"
    require "support/cross_tenant_case"

    class CrossTenantManageIdentifiersTest < CrossTenantCase
      test "every manage API field and mutation refuses another tenant's identifiers" do
        each_operation do |kind, field|
          identifier_arguments(field).flat_map { |path, argument| identifiers_for(argument).map { |value| [ path, value ] } }.each do |path, value|
            query = operation(kind, field, path => value)

            probe("#{kind} #{field.graphql_name} #{path.join('.')}=#{value}", host: @alpha.host, sent: [ value ]) do
              post "/manage/graphql", params: { query: query }.to_json, headers: json_headers(bearer_headers(@alpha))
            end
          end
        end

        assert_no_leaks
      end
    end
  end
end
