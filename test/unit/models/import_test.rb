module Masks
  module Server
    require "test_helper"

    class ImportTest < ActiveSupport::TestCase
      PASSWORD = "the-password-from-before".freeze

      def digest(password = PASSWORD)
        BCrypt::Password.create(password, cost: BCrypt::Engine::MIN_COST).to_s
      end

      def import(tenant: @tenant, &block)
        Import.apply!(tenant: tenant, &block)
      end

      test "an account arrives with its bcrypt password and signs in with it" do
        confirmed = 2.days.ago.change(usec: 0)
        held = digest

        done = import do
          actor email: "Ada@Example.com", password_digest: held, name: "Ada Lovelace", email_verified_at: confirmed
        end

        ada = done.created.first
        assert_equal [ ada ], done.created
        assert_empty done.kept
        assert_equal "ada@example.com", ada.email
        assert_equal "ada", ada.nickname
        assert_equal "Ada Lovelace", ada.name
        assert_equal confirmed, ada.email_verified_at
        assert ada.activated?

        within do
          assert_equal ada, Actor.authenticate("ada@example.com", PASSWORD)
          assert_nil Actor.authenticate("ada@example.com", "another")
        end
      end

      test "a second run keeps the account it finds" do
        held, changed = digest, digest("changed")
        import { actor email: "ada@example.com", password_digest: held }

        done = import { actor email: "ada@example.com", password_digest: changed }

        assert_empty done.created
        assert_equal 1, done.kept.size
        within { assert_equal done.kept.first, Actor.authenticate("ada@example.com", PASSWORD) }
        assert_match "imported 0 accounts", done.summary
        assert_match "1 was already there", done.summary
      end

      test "a nickname that is taken gets a number" do
        create_actor(nickname: "ada")
        held = digest

        done = import { actor email: "ada@example.org", password_digest: held }

        assert_equal "ada2", done.created.first.nickname
      end

      test "a nickname given up recently is passed over too" do
        released = create_actor(nickname: "ada")
        within { released.update!(nickname: "lovelace") }
        held = digest

        done = import { actor email: "ada@example.org", password_digest: held }

        assert_equal "ada2", done.created.first.nickname
      end

      test "a nickname can be named" do
        held = digest
        done = import { actor email: "ada@example.org", nickname: "countess", password_digest: held }

        assert_equal "countess", done.created.first.nickname
      end

      test "an account without a password is active, so a reset link reaches it" do
        done = import { actor email: "bob@example.com" }

        bob = done.created.first
        assert bob.activated?
        assert_not bob.password?
        within { assert_nil Actor.authenticate("bob@example.com", PASSWORD) }
        with_mailer { assert Recoveries.mailable?(bob) }
      end

      test "an argon2id password signs in once, and becomes masks' own hash" do
        held = Argon2id::Password.create(PASSWORD, m_cost: 1024, t_cost: 1, parallelism: 2).to_s
        ada = import { actor email: "ada@example.com", password_digest: held }.created.first

        within do
          assert_nil Actor.authenticate("ada@example.com", "another")
          assert_equal held, ada.reload.password_digest

          assert_equal ada, Actor.authenticate("ada@example.com", PASSWORD)
          assert_not ImportedHash.holds?(ada.reload.password_digest)
          assert BCrypt::Password.valid_hash?(ada.password_digest)
          assert_equal ada, Actor.authenticate("ada@example.com", PASSWORD)
        end
      end

      test "an imported password changes like any other" do
        held = Argon2id::Password.create(PASSWORD, m_cost: 1024, t_cost: 1).to_s
        ada = import { actor email: "ada@example.com", password_digest: held }.created.first

        within do
          assert_not ada.change_password!("another", "a-new-long-password")
          assert ada.change_password!(PASSWORD, "a-new-long-password")
          assert_equal ada, Actor.authenticate("ada@example.com", "a-new-long-password")
        end
      end

      test "a password changed while the imported one is checked is kept" do
        held = Argon2id::Password.create(PASSWORD, m_cost: 1024, t_cost: 1).to_s
        ada = import { actor email: "ada@example.com", password_digest: held }.created.first

        within do
          stale = Actor.find(ada.id)
          ada.activate!("a-new-long-password")

          assert stale.authenticate(PASSWORD)
          assert_equal ada, Actor.authenticate("ada@example.com", "a-new-long-password")
        end
      end

      test "a bcrypt hash at another cost is replaced with one at masks' cost" do
        held = BCrypt::Password.create(PASSWORD, cost: BCrypt::Engine::MIN_COST + 1).to_s
        ada = import { actor email: "ada@example.com", password_digest: held }.created.first

        within do
          assert_equal ada, Actor.authenticate("ada@example.com", PASSWORD)
          assert_equal ImportedHash.cost, BCrypt::Password.new(ada.reload.password_digest).cost
        end
      end

      test "a digest that is not bcrypt is refused by address" do
        error = assert_raises(Import::Invalid) { import { actor email: "ada@example.com", password_digest: "pbkdf2$abc" } }

        assert_equal "ada@example.com: the password digest is not bcrypt, argon2id, or PBKDF2", error.message
      end

      test "an attribute an actor does not have is refused by name" do
        error = assert_raises(Import::Invalid) { import { actor email: "ada@example.com", favorite: "blue" } }

        assert_equal "ada@example.com: favorite is not a column of an actor", error.message
      end

      test "an account needs an address" do
        error = assert_raises(Import::Invalid) { import { actor email: " " } }

        assert_equal "an imported account needs an email address", error.message
      end

      test "the tenant is named by subdomain or found alone" do
        done = import(tenant: @tenant.subdomain) { actor email: "ada@example.com" }
        assert_equal @tenant, done.tenant

        other_tenant
        error = assert_raises(Import::Invalid) { import(tenant: nil) { actor email: "bob@example.com" } }
        assert_match "name the tenant with tenant:", error.message

        error = assert_raises(Import::Invalid) { import(tenant: "nowhere") { actor email: "bob@example.com" } }
        assert_equal "no tenant called nowhere", error.message
      end

      test "the block can take the import" do
        done = import { |held| held.actor email: "ada@example.com" }

        assert_equal 1, done.created.size
      end
    end
  end
end
