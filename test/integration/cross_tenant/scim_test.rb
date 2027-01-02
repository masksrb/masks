module Masks
  module Server
    require "test_helper"
    require "support/cross_tenant_case"

    class CrossTenantScimTest < CrossTenantCase
      test "one tenant's SCIM token reaches nothing of another's" do
        scim_paths.each do |path|
          %i[get put patch delete].each do |verb|
            probe("SCIM #{verb} #{path} on alpha", host: @alpha.host, sent: [ path ]) do
              send(verb, path, params: { schemas: [], Operations: [] }.to_json, headers: scim_headers(@alpha))
            end
          end

          probe("SCIM get #{path} on bravo", host: @bravo.host, sent: [ path ], private_only: true) do
            get path, headers: scim_headers(@alpha)
          end
        end

        assert_no_leaks
      end
    end
  end
end
