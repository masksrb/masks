module Masks
  module Server
    class ImportedHash
      class Malformed < StandardError; end

      ARGON2ID = "argon2id".freeze
      PBKDF2 = "pbkdf2".freeze
      BCRYPT = "bcrypt".freeze

      ARGON2ID_PATTERN = %r{\A\$argon2id\$v=19\$m=(\d{1,7}),t=(\d{1,3}),p=(\d{1,3})\$([A-Za-z0-9+/]+)\$([A-Za-z0-9+/]+)\z}
      PBKDF2_PATTERN = %r{\A\$pbkdf2(?:-(sha1|sha224|sha256|sha384|sha512))?\$(\d{1,8})\$([A-Za-z0-9+./]+)\$([A-Za-z0-9+./]+)\z}

      BCRYPT_PATTERN = %r{\A\$2[abxy]\$(\d\d)\$[A-Za-z0-9./]{53}\z}
      BCRYPT_RECIPE = /\A\$2_\$/

      MOST_MEMORY = 128 * 1024
      MOST_MEMORY_PASSES = 512 * 1024
      MOST_LANES = 16
      MOST_ROUNDS = 2_000_000
      FEWEST_ROUNDS = 1_000
      MOST_BCRYPT_COST = 14
      SALT_BYTES = (8..64)
      KEY_BYTES = (16..64)

      KEYCLOAK_PBKDF2 = { "pbkdf2" => "sha1", "pbkdf2-sha256" => "sha256", "pbkdf2-sha512" => "sha512" }.freeze

      RECIPES = 4
      RECIPES_FOR = 5.minutes

      class << self
        def digest(given)
          return nil if given.blank?

          text = given.is_a?(Hash) || given.to_s.lstrip.start_with?("{") ? from_keycloak(given) : given.to_s

          new(text).bounded!.to_s
        end

        def holds?(digest)
          digest.present? && BCRYPT_PATTERN.match(digest)&.[](1).to_i != cost
        end

        def cost
          ActiveModel::SecurePassword.min_cost ? BCrypt::Engine::MIN_COST : BCrypt::Engine.cost
        end

        def recipes(tenant)
          ::Rails.cache.fetch(recipes_key(tenant), expires_in: RECIPES_FOR) { held_recipes }
        end

        def forget_recipes!(tenant)
          ::Rails.cache.delete(recipes_key(tenant))
        end

        def burn(password, tenant: Current.tenant, except: nil)
          return if tenant.nil?

          (recipes(tenant) - [ except ]).each { |recipe| decoy(recipe).matches?(password) }
        end

        def refuse!(message)
          raise Malformed, message
        end

        def bcrypt_recipe(cost)
          format("$2_$%02d$", cost)
        end

        private

          def recipes_key(tenant)
            "imported-hash-recipes:#{tenant.id}"
          end

          def held_recipes
            imported = Actor.where.not(password_digest: nil).where.not("password_digest LIKE ?", "#{bcrypt_recipe(cost)}%")
            found = []

            while found.size < RECIPES && (digest = imported.pick(:password_digest))
              recipe = new(digest).recipe
              found << recipe
              imported = imported.where.not("password_digest LIKE ?", "#{recipe}%")
            end

            found
          end

          def decoy(recipe)
            return new("#{recipe.sub(BCRYPT_RECIPE, '$2a$')}#{'.' * 53}") if recipe.match?(BCRYPT_RECIPE)

            new("#{recipe}#{encoded('masks-decoy-salt')}$#{encoded('masks-decoy-key-of-32-bytes-long')}")
          end

          def encoded(bytes)
            [ bytes ].pack("m0").delete("=")
          end

          def from_keycloak(given)
            credential = mapping(given)
            data = mapping(credential["credentialData"])
            secret = mapping(credential["secretData"])
            salt = keycloak_bytes(secret["salt"])
            value = keycloak_bytes(secret["value"])
            algorithm = data["algorithm"].to_s

            if algorithm == "argon2"
              options = mapping(data["additionalParameters"] || {}).transform_values { |held| Array(held).first.to_s }
              refuse!("Keycloak's argon2 type #{options['type']} is not argon2id") unless options["type"] == "id"
              refuse!("Keycloak's argon2 version #{options['version']} is not 1.3") unless options["version"] == "1.3"

              "$argon2id$v=19$m=#{options['memory']},t=#{data['hashIterations']},p=#{options['parallelism']}$#{salt}$#{value}"
            else
              digest = KEYCLOAK_PBKDF2[algorithm] || refuse!("Keycloak's algorithm #{algorithm.inspect} is not PBKDF2 or argon2")

              "$pbkdf2-#{digest}$#{data['hashIterations']}$#{salt}$#{value}"
            end
          end

          def keycloak_bytes(value)
            encoded(value.to_s.unpack1("m0"))
          rescue ArgumentError
            refuse!("Keycloak's salt or value is not base64")
          end

          def mapping(given)
            held = given.is_a?(String) ? JSON.parse(given) : given

            held.is_a?(Hash) ? held.deep_stringify_keys : refuse!("it is not a Keycloak password credential")
          rescue JSON::ParserError
            refuse!("it is not a Keycloak password credential")
          end
      end

      attr_reader :recipe

      def initialize(text)
        @text = text.to_s

        if (match = ARGON2ID_PATTERN.match(@text))
          argon2id(*match.captures)
        elsif (match = PBKDF2_PATTERN.match(@text))
          pbkdf2(*match.captures)
        elsif (match = BCRYPT_PATTERN.match(@text))
          bcrypt(match[1].to_i)
        else
          self.class.refuse!("the password digest is not bcrypt, argon2id, or PBKDF2")
        end
      end

      def to_s
        @text
      end

      def bounded!
        limits.each { |name, (value, range)| within!(value, range, name) }

        self
      end

      def matches?(password)
        case @algorithm
        when ARGON2ID then Argon2id::Password.new(@text) == password.to_s
        when BCRYPT then BCrypt::Password.new(@text).is_password?(password.to_s)
        else pbkdf2_matches?(password.to_s)
        end
      end

      private

        def pbkdf2_matches?(password)
          length = [ @key.bytesize, OpenSSL::Digest.new(@hash).digest_length ].min
          derived = OpenSSL::KDF.pbkdf2_hmac(password, salt: @salt, iterations: @rounds, length: length, hash: @hash)

          OpenSSL.fixed_length_secure_compare(derived, @key.byteslice(0, length))
        end

        def argon2id(memory, passes, lanes, salt, key)
          @algorithm = ARGON2ID
          @recipe = "$argon2id$v=19$m=#{memory},t=#{passes},p=#{lanes}$"
          @memory, @passes, @lanes = [ memory, passes, lanes ].map(&:to_i)
          @salt, @key = bytes(salt), bytes(key)
        end

        def pbkdf2(hash, rounds, salt, key)
          @algorithm = PBKDF2
          @recipe = "$pbkdf2#{"-#{hash}" if hash}$#{rounds}$"
          @hash = hash || "sha1"
          @rounds = rounds.to_i
          @salt, @key = bytes(salt.tr(".", "+")), bytes(key.tr(".", "+"))
        end

        def bcrypt(cost)
          @algorithm = BCRYPT
          @recipe = self.class.bcrypt_recipe(cost)
          @cost = cost
        end

        def limits
          return { "bcrypt cost" => [ @cost, BCrypt::Engine::MIN_COST..MOST_BCRYPT_COST ] } if @algorithm == BCRYPT

          lengths = { "salt length" => [ @salt.bytesize, SALT_BYTES ], "key length" => [ @key.bytesize, KEY_BYTES ] }
          return { "PBKDF2 rounds" => [ @rounds, FEWEST_ROUNDS..MOST_ROUNDS ] }.merge(lengths) if @algorithm == PBKDF2

          {
            "argon2id passes" => [ @passes, 1.. ],
            "argon2id lanes" => [ @lanes, 1..MOST_LANES ],
            "argon2id memory in kibibytes" => [ @memory, (8 * @lanes)..MOST_MEMORY ],
            "argon2id memory times its passes" => [ @memory * @passes, ..MOST_MEMORY_PASSES ]
          }.merge(lengths)
        end

        def bytes(text)
          text.ljust((text.length + 3) / 4 * 4, "=").unpack1("m0")
        rescue ArgumentError
          self.class.refuse!("its salt or key is not base64")
        end

        def within!(value, range, name)
          return if range.cover?(value)

          limits = [ ("at least #{range.begin}" if range.begin), ("at most #{range.end}" if range.end) ].compact.join(" and ")

          self.class.refuse!("its #{name} must be #{limits}, and is #{value}")
        end
    end
  end
end
