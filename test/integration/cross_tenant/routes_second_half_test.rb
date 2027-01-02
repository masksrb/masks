module Masks
  module Server
    require "test_helper"
    require "support/cross_tenant_case"

    class CrossTenantRoutesSecondHalfTest < CrossTenantCase
      self.routes_part = [ 1, 2 ]

      test "a manager of one tenant reaches nothing of another's through any route on their own host" do
        each_route do |verb, path, params_for_path|
          params_for_path.each do |filled|
            [ bearer_headers(@alpha), cookie_headers(@alpha) ].each do |headers|
              probe("#{verb} #{filled} on alpha", host: @alpha.host, sent: [ filled, bravo_params ]) do
                send(verb, filled, params: bravo_params, headers: headers)
              end
            end
          end
        end

        assert_no_leaks
      end
    end
  end
end
