module Masks
  module Server
    require "test_helper"
    require "support/cross_tenant_case"

    class CrossTenantHostsSecondThirdTest < CrossTenantCase
      self.routes_part = [ 1, 3 ]

      test "one tenant's cookies, bearer tokens, and client credentials open nothing on another tenant's host" do
        each_route do |verb, path, params_for_path|
          params_for_path.each do |filled|
            [ bearer_headers(@alpha), cookie_headers(@alpha), client_headers(@alpha) ].each do |headers|
              probe("#{verb} #{filled} on bravo", host: @bravo.host, sent: [ filled, alpha_params ], private_only: true) do
                send(verb, filled, params: alpha_params, headers: headers)
              end
            end
          end
        end

        assert_no_leaks
      end
    end
  end
end
