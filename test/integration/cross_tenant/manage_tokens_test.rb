module Masks
  module Server
    require "test_helper"
    require "support/cross_tenant_case"

    class CrossTenantManageTokensTest < CrossTenantCase
      test "one tenant's manage token reads nothing on another tenant's manage API" do
        each_operation do |kind, field|
          next if kind == :mutation && identifier_arguments(field).empty?

          probe("#{kind} #{field.graphql_name} on bravo", host: @bravo.host, sent: [], private_only: true) do
            post "/manage/graphql", params: { query: operation(kind, field) }.to_json, headers: json_headers(bearer_headers(@alpha))
          end
        end

        assert_no_leaks
      end
    end
  end
end
