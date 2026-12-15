module Masks
  module Server
    require "test_helper"

    class ClientSecretTest < ActiveSupport::TestCase
      setup do
        @client = create_client(token_endpoint_auth_method: "client_secret_basic")
        @secret = within { @client.issue_secret!.tap { @client.save! } }
      end

      def bcrypt_checks
        count = 0
        compare = BCrypt::Password.instance_method(:==)
        BCrypt::Password.define_method(:==) do |other|
          count += 1
          compare.bind_call(self, other)
        end
        yield
        count
      ensure
        BCrypt::Password.define_method(:==, compare)
      end

      test "a right secret is checked without bcrypt, and a wrong one still pays for it" do
        assert_equal 0, bcrypt_checks { assert within { @client.reload.authenticate_secret(@secret) } }
        assert_equal 1, bcrypt_checks { assert_not within { @client.reload.authenticate_secret("#{@secret}x") } }
      end

      test "a check written for an older digest never lets that digest's secret in" do
        old_check = @client.secret_check
        fresh = within { @client.issue_secret!.tap { @client.save! } }
        within { @client.update_column(:secret_check, old_check) }

        assert_not within { @client.reload.authenticate_secret(@secret) }
        assert within { @client.reload.authenticate_secret(fresh) }
      end

      test "a client with only a bcrypt digest gets its check on the first right secret" do
        within { @client.update_column(:secret_check, nil) }

        assert_equal 1, bcrypt_checks { assert within { @client.reload.authenticate_secret(@secret) } }
        assert_predicate within { @client.reload.secret_check }, :present?
        assert_equal 0, bcrypt_checks { assert within { @client.reload.authenticate_secret(@secret) } }
      end

      test "a check made under another key is rewritten once the bcrypt digest agrees" do
        within { @client.update_column(:secret_check, "0" * 64) }

        assert within { @client.reload.authenticate_secret(@secret) }
        assert_not_equal "0" * 64, within { @client.reload.secret_check }
      end
    end
  end
end
