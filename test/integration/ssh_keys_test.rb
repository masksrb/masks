module Masks
  module Server
    require "test_helper"

    class SshKeysTest < ActionDispatch::IntegrationTest
      KEY = "ssh-ed25519 #{Base64.strict_encode64([ 11 ].pack('N') + 'ssh-ed25519' + [ 32 ].pack('N') + ('k' * 32))}".freeze

      setup do
        host! host_for(@tenant)
        ::Rails.cache.clear
        @tenant.update!(ldap_enabled: true, ldap_posix: true)
        @actor = create_actor(@tenant, nickname: "ada", email: "ada@example.com")
      end

      def held
        within { SshKey.where(actor: @actor).to_a }
      end

      def events(action)
        within { Event.where(action: action).to_a }
      end

      test "a person adds a key and removes it, and both are recorded" do
        sign_in_as(@actor)
        post "/account/ssh_keys", params: { public_key: "#{KEY} ada@laptop" }
        follow_redirect!

        assert_equal "ada@laptop", held.sole.name
        assert_equal KEY, held.sole.public_key
        assert_select "#ssh-keys .item-name", text: /ada@laptop/
        assert_equal held.sole.fingerprint, events(Event::SSH_KEY_ADDED).sole.details["fingerprint"]

        post "/account/ssh_keys", params: { public_key: KEY }
        assert_equal 1, held.size

        delete "/account/ssh_keys/#{held.sole.id}"
        assert_empty held
        assert_equal 1, events(Event::SSH_KEY_REMOVED).size
      end

      test "a key that is refused says why and is not kept" do
        sign_in_as(@actor)
        post "/account/ssh_keys", params: { public_key: "command=\"id\" #{KEY}" }

        assert_equal I18n.t("ssh_keys.refused.options"), flash[:alert]
        assert_empty held
        assert_empty events(Event::SSH_KEY_ADDED)
      end

      test "a stale session signs in again before it adds a key" do
        sign_in_as(@actor)

        travel 2.hours do
          post "/account/ssh_keys", params: { public_key: KEY }
        end

        assert_empty held
      end

      test "nobody removes another person's key" do
        other = create_actor(@tenant, nickname: "bob")
        theirs = within { SshKey.add!(actor: other, text: KEY) }
        sign_in_as(@actor)
        delete "/account/ssh_keys/#{theirs.id}"

        assert within { SshKey.exists?(theirs.id) }
      end

      test "the section is not offered while Linux accounts are off" do
        @tenant.update!(ldap_posix: false)
        sign_in_as(@actor)
        get "/"
        assert_select "#ssh-keys", count: 0

        post "/account/ssh_keys", params: { public_key: KEY }
        assert_empty held
      end

      test "a person cannot take another name on the servers" do
        sign_in_as(@actor)
        patch "/account/profile", params: { name: "Ada", nickname: "deploy" }

        assert_equal "ada", within { @actor.reload.nickname }
      end
    end
  end
end
