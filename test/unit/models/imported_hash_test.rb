module Masks
  module Server
    require "test_helper"

    class ImportedHashTest < ActiveSupport::TestCase
      PASSWORD = "the-password-from-before".freeze
      ARGON2ID = "$argon2id$v=19$m=256,t=2,p=1$c29tZXNhbHQ$nf65EOgLrQMR/uIPnA4rEsF5h7TKyQwu9U1bMCHGi/4".freeze
      LONG = [ "passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096 ].freeze
      VECTORS = {
        "sha1" => "3d2eec4fe41c849b80c8d83662c0e44a8b291a96",
        "sha256" => "348c89dbcbd32b2f32d814b8116e84cf2b17347ebc1800181c4e2a1fb8dd53e1",
        "sha512" => "8c0511f4c6e597c6ac6315d8f0362e225f3c501495ba23b868c005174dc4ee71" \
                    "115b59f9e60cd9532fa33e0f75aefe30225c583a186cd82bd4daea9724a3d3b8"
      }.freeze

      def adapted(bytes)
        [ bytes ].pack("m0").delete("=").tr("+", ".")
      end

      def pbkdf2(password = PASSWORD, hash: "sha512", rounds: 1000, salt: "sixteen-byte-sal", length: 64)
        key = OpenSSL::KDF.pbkdf2_hmac(password, salt: salt, iterations: rounds, length: length, hash: hash)

        "$pbkdf2-#{hash}$#{rounds}$#{adapted(salt)}$#{adapted(key)}"
      end

      def keycloak(algorithm:, value:, salt:, iterations:, nested: true, **additional)
        secret = { value: [ value ].pack("m0"), salt: [ salt ].pack("m0"), additionalParameters: {} }
        data = { hashIterations: iterations, algorithm: algorithm, additionalParameters: additional }
        held = { secretData: secret, credentialData: data }

        { type: "password" }.merge(nested ? held.transform_values(&:to_json) : held)
      end

      def refused(digest)
        assert_raises(ImportedHash::Malformed) { ImportedHash.digest(digest) }.message
      end

      test "the argon2 reference implementation's argon2id vector verifies" do
        held = ImportedHash.new(ImportedHash.digest(ARGON2ID))

        assert held.matches?("password")
        assert_not held.matches?("Password")
      end

      test "the published PBKDF2 vectors verify" do
        password, salt, rounds = LONG

        VECTORS.each do |hash, key|
          held = ImportedHash.new(ImportedHash.digest("$pbkdf2-#{hash}$#{rounds}$#{adapted(salt)}$#{adapted([ key ].pack('H*'))}"))

          assert held.matches?(password), hash
          assert_not held.matches?("#{password}x"), hash
        end
      end

      test "a PBKDF2 hash that names no hash is SHA-1" do
        assert ImportedHash.new(pbkdf2(hash: "sha1", length: 20).sub("pbkdf2-sha1", "pbkdf2")).matches?(PASSWORD)
      end

      test "Keycloak's PBKDF2 credential verifies, with its nested JSON as text or as objects" do
        key = OpenSSL::KDF.pbkdf2_hmac(PASSWORD, salt: "sixteen-byte-sal", iterations: 1000, length: 64, hash: "sha256")
        held = { algorithm: "pbkdf2-sha256", value: key, salt: "sixteen-byte-sal", iterations: 1000 }

        [ keycloak(**held), keycloak(**held, nested: false), keycloak(**held).to_json ].each do |given|
          digest = ImportedHash.digest(given)

          assert_match(/\A\$pbkdf2-sha256\$1000\$/, digest)
          assert ImportedHash.new(digest).matches?(PASSWORD)
        end
      end

      test "Keycloak's argon2 credential verifies" do
        made = Argon2id::Password.create(PASSWORD, m_cost: 7168, t_cost: 1)
        digest = ImportedHash.digest(keycloak(algorithm: "argon2", value: made.output, salt: made.salt, iterations: 1,
                                              hashLength: [ "32" ], memory: [ "7168" ], type: [ "id" ], version: [ "1.3" ], parallelism: [ "1" ]))

        assert_equal made.to_s, digest
        assert ImportedHash.new(digest).matches?(PASSWORD)
      end

      test "a cost over the limit is refused" do
        assert_match "argon2id memory in kibibytes must be at least 8 and at most 131072", refused(ARGON2ID.sub("m=256", "m=4000000"))
        assert_match "argon2id memory times its passes", refused(ARGON2ID.sub("m=256,t=2", "m=65536,t=99"))
        assert_match "argon2id passes", refused(ARGON2ID.sub("t=2", "t=0"))
        assert_match "argon2id lanes", refused(ARGON2ID.sub("p=1", "p=64"))
        assert_match "PBKDF2 rounds", refused(pbkdf2.sub("$1000$", "$99999999$"))
        assert_match "PBKDF2 rounds", refused(pbkdf2.sub("$1000$", "$1$"))
        assert_match "bcrypt cost", refused("$2a$31$#{'a' * 53}")
      end

      test "a malformed hash is refused" do
        short = [ "abc" ].pack("m0")

        assert_match "salt length", refused("$pbkdf2-sha512$1000$#{short}$#{adapted('k' * 64)}")
        assert_match "key length", refused("$pbkdf2-sha512$1000$#{adapted('s' * 16)}$#{short}")
        assert_match "not bcrypt, argon2id, or PBKDF2", refused(ARGON2ID.sub("argon2id", "argon2i"))
        assert_match "not bcrypt, argon2id, or PBKDF2", refused("#{ARGON2ID}\n")
        assert_match "not a Keycloak password credential", refused("{broken")
        assert_match "is not PBKDF2 or argon2", refused(keycloak(algorithm: "md5", value: "v" * 32, salt: "s" * 16, iterations: 1000))
      end

      test "every wrong password costs the same hashes, whoever it names" do
        create_actor(nickname: "own", password: PASSWORD)
        held = pbkdf2(rounds: 1500)
        Import.apply!(tenant: @tenant) do
          actor email: "argon@example.com", password_digest: ARGON2ID
          actor email: "pbkdf@example.com", password_digest: held
        end

        costs = %w[own argon@example.com pbkdf@example.com nobody].map do |named|
          within { hashed { assert_nil Actor.authenticate(named, "a-wrong-password") } }
        end

        assert_equal [ "$2_$", "$argon2id$v=19$m=256,t=2,p=1$", "$pbkdf2-sha512$1500$" ], costs.first
        assert_equal 1, costs.uniq.size
      end

      test "a tenant with no imported hash does no more than it did" do
        create_actor(nickname: "own", password: PASSWORD)

        within { assert_equal [ "$2_$" ], hashed { Actor.authenticate("nobody", "a-wrong-password") } }
      end

      private

        def hashed
          seen = []
          foreign = ImportedHash.instance_method(:matches?)
          own = BCrypt::Password.instance_method(:==)
          ImportedHash.define_method(:matches?) { |password| seen << recipe && foreign.bind_call(self, password) }
          BCrypt::Password.define_method(:==) { |other| seen << "$2_$" && own.bind_call(self, other) }
          BCrypt::Password.alias_method(:is_password?, :==)

          yield
          seen.sort
        ensure
          ImportedHash.define_method(:matches?, foreign)
          BCrypt::Password.define_method(:==, own)
          BCrypt::Password.alias_method(:is_password?, :==)
        end
    end
  end
end
