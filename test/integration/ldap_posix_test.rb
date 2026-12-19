module Masks
  module Server
    require "test_helper"
    require_relative "../support/ldap_client"

    class LdapPosixTest < ActiveSupport::TestCase
      KEY = "ssh-ed25519 #{Base64.strict_encode64([ 11 ].pack('N') + 'ssh-ed25519' + [ 32 ].pack('N') + ('k' * 32))}".freeze

      setup do
        ::Rails.cache.clear
        @alice = create_actor(@tenant, nickname: "alice", name: "Älice: Liddell", email: "alice@example.invalid")
        @bob = create_actor(@tenant, nickname: "bob", email: "bob@example.invalid")
        @staff = within { Group.create!(key: "staff", name: "Staff").tap { |group| group.add!(@alice) } }
        @tenant.update!(ldap_enabled: true, ldap_posix: true)
        within { Posix.settle! }
        within { SshKey.add!(actor: @alice, text: "#{KEY} laptop") }

        @credential = within { LdapCredential.issue!(label: "sssd", by: nil) }
        @listener = Ldap::Listener.new(host: "127.0.0.1", port: 0, logger: Logger.new(nil)).start
        @client = LdapClient.new(@listener.port)
        assert_equal 0, @client.bind("cn=sssd,ou=services,#{base}", @credential.secret).code
      end

      teardown do
        @client&.close
        @listener&.stop
      end

      def base
        "dc=#{@tenant.subdomain},dc=masks"
      end

      def search(filter)
        _result, found = @client.search(base, filter: filter)
        found.map(&:attributes)
      end

      def uids(filter)
        search(filter).map { |held| held["uid"]&.first }
      end

      test "a person is served as a Linux account, with ids above the system ranges and their keys" do
        person = search("(uid=alice)").sole

        assert_empty %w[posixAccount shadowAccount ldapPublicKey] - person["objectClass"]
        assert_operator person["uidNumber"].first.to_i, :>=, Posix::FIRST
        assert_equal person["uidNumber"], person["gidNumber"]
        assert_equal [ "/home/alice" ], person["homeDirectory"]
        assert_equal [ "/bin/bash" ], person["loginShell"]
        assert_equal [ KEY ], person["sshPublicKey"]
        refute_includes person["gecos"].first, ":"
      end

      test "a group is served with its id and its members' names" do
        group = search("(&(objectClass=posixGroup)(cn=staff))").sole

        assert_equal [ "alice" ], group["memberUid"]
        assert_operator group["gidNumber"].first.to_i, :>=, Posix::FIRST
      end

      test "the searches sssd makes find the right people" do
        number = within { @alice.reload.uid_number }

        assert_equal [ "alice" ], uids("(&(uid=alice)(objectclass=posixAccount)(&(uidNumber=*)(!(uidNumber=0))))")
        assert_equal [ "alice" ], uids("(&(uidNumber=#{number})(objectclass=posixAccount)(uid=*)(&(uidNumber=*)(!(uidNumber=0))))")
        assert_equal %w[alice bob], uids("(&(objectclass=posixAccount)(uidNumber>=9999))").sort
        assert_empty uids("(&(objectclass=posixAccount)(uidNumber>=99999))")
        assert_empty uids("(uidNumber=abc)")
        assert_equal [ "alice" ], uids("(&(objectclass=posixAccount)(memberOf=cn=staff,ou=groups,#{base}))")
      end

      test "a suspended person serves no account and no keys" do
        within { @alice.reload.update!(suspended_at: Time.current) }

        assert_empty search("(uid=alice)")
        assert_empty search("(sshPublicKey=*)")
      end

      test "nothing of it is served while Linux accounts are off" do
        @tenant.update!(ldap_posix: false)
        person = search("(uid=alice)").sole

        assert_empty person.keys & %w[uidNumber gidNumber homeDirectory loginShell sshPublicKey]
        refute_includes person["objectClass"], "posixAccount"
      end

      test "an id is never used again after its account is gone" do
        number = within { @bob.reload.uid_number }
        within { @bob.destroy! }
        carol = create_actor(@tenant, nickname: "carol")
        within { Posix.settle! }

        assert_operator within { carol.reload.uid_number }, :>, number
        within do
          carol.gid_number = carol.uid_number = number
          refute carol.valid?
        end
      end

      test "a name a server keeps for itself is never served as an account" do
        create_actor(@tenant, nickname: "root")
        create_actor(@tenant, nickname: "ubuntu")

        assert_nil search("(uid=root)").sole["uidNumber"]
        assert_nil search("(uid=ubuntu)").sole["uidNumber"]
      end

      test "a group named after one a server trusts is never served as a Linux group" do
        within { %w[sudo wheel docker adm lxd root].each { |key| Group.create!(key: key, name: key).add!(@alice) } }
        within { Group.find_by!(key: "sudo").update!(gid_number: 2001) }

        assert_equal [ "staff" ], search("(objectClass=posixGroup)").map { |held| held["cn"].first }
        assert_empty search("(gidNumber=2001)")
        assert_equal [ "alice" ], uids("(memberOf=cn=sudo,ou=groups,#{base})")
      end

      test "a person named after a group a server trusts has no account, because their own group takes their name" do
        %w[sudo Wheel docker lxd].each { |nickname| create_actor(@tenant, nickname: nickname) }

        assert_equal %w[alice bob], uids("(objectClass=posixAccount)").sort
      end

      test "a person named after a group has no account, so they never pass for the group" do
        engineers = create_actor(@tenant, nickname: "Engineers")
        within { @staff.add!(engineers) }
        assert_includes uids("(objectClass=posixAccount)"), "Engineers"

        group = within { Group.create!(key: "engineers", name: "Engineers") }

        refute_includes uids("(objectClass=posixAccount)"), "Engineers"
        assert_equal [ "alice" ], search("(&(objectClass=posixGroup)(cn=staff))").sole["memberUid"]
        within { refute engineers.reload.posix? }

        within { group.destroy! }
        assert_includes uids("(objectClass=posixAccount)"), "Engineers"
      end

      test "a manager sets the ids of an account that moves in" do
        within do
          @alice.reload.update!(uid_number: 1001, home_directory: "/srv/alice", login_shell: "/bin/zsh")
          assert_equal 1001, @alice.gid_number

          [ 0, 999, 65_534, 2**31 ].each { |number| refute @bob.reload.tap { |held| held.uid_number = number }.valid?, number }
          refute @bob.reload.tap { |held| held.uid_number = 1001 }.valid?
          refute @bob.reload.tap { |held| held.gid_number = 1001 }.valid?
          assert @bob.reload.tap { |held| held.gid_number = @staff.reload.gid_number }.valid?
          [ "srv", "/a/../b", "/a:b", "/a\n" ].each { |path| refute @bob.reload.tap { |held| held.home_directory = path }.valid?, path.inspect unless path.strip == "/a" }
        end

        person = search("(uidNumber=1001)").sole
        assert_equal [ "/srv/alice" ], person["homeDirectory"]
        assert_equal [ "/bin/zsh" ], person["loginShell"]
      end

      test "a hand-set group id that people already hold is refused" do
        within { refute @staff.reload.tap { |group| group.gid_number = @bob.reload.gid_number }.valid? }
      end
    end
  end
end
