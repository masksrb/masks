module Masks
  module Server
    require "test_helper"

    class DialectTest < ActiveSupport::TestCase
      test "a JSON list column that holds something other than a list matches nothing and breaks nothing" do
        listed = create_client(name: "Listed", resources: [ "https://api.example.com" ])
        odd = create_client(name: "Odd")
        within { odd.update_column(:resources, "https://api.example.com") }

        found = within { Client.where(Dialect.includes("clients.resources"), "https://api.example.com").pluck(:id) }

        assert_equal [ listed.id ], found
      end
    end
  end
end
