module Masks
  module Server
    class SigningKey < ApplicationRecord
      include TenantScoped

      SIZE = 4096
      RSA = "RS256".freeze
      EC = "ES256".freeze
      EC384 = "ES384".freeze
      POST_QUANTUM = MlDsa::ALGORITHM
      CURVES = { EC384 => [ "secp384r1", "P-384", 48 ], EC => [ "prime256v1", "P-256", 32 ] }.freeze
      TENANT_ALGORITHMS = [ RSA, EC384, EC ].freeze
      ALGORITHMS = [ *TENANT_ALGORITHMS, POST_QUANTUM ].freeze
      DIGESTS = { RSA => OpenSSL::Digest::SHA256, EC384 => OpenSSL::Digest::SHA384, EC => OpenSSL::Digest::SHA256 }.freeze
      ALGORITHM = RSA
      OVERLAP = 24.hours

      encrypts :private_pem

      validates :algorithm, inclusion: { in: ALGORITHMS }

      scope :active, -> { where(retired_at: nil).where.not(activated_at: nil).order(activated_at: :desc) }
      scope :staged, -> { where(activated_at: nil, retired_at: nil).order(created_at: :desc) }
      scope :published, -> { where("retired_at IS NULL OR retired_at > ?", Time.current).order(activated_at: :desc) }
      scope :signing, ->(algorithm) { where(algorithm: algorithm) }

      class << self
        attr_writer :generator

        def generator
          @generator ||= ->(algorithm) { curved(algorithm) || post_quantum(algorithm) || OpenSSL::PKey::RSA.generate(SIZE) }
        end

        def curved(algorithm)
          OpenSSL::PKey::EC.generate(CURVES[algorithm].first) if CURVES.key?(algorithm)
        end

        def post_quantum(algorithm)
          MlDsa.generate if algorithm == POST_QUANTUM
        end

        def generate!(tenant:, activate: true, algorithm: tenant.signing_algorithm)
          raise ArgumentError, "#{algorithm} is not a signing algorithm masks offers" unless ALGORITHMS.include?(algorithm)

          pkey = generator.call(algorithm)
          kid = SecureRandom.uuid

          create!(
            tenant: tenant,
            kid: kid,
            algorithm: algorithm,
            private_pem: pkey.private_to_pem,
            public_jwk: jwk_for(pkey, kid, algorithm),
            activated_at: (Time.current if activate)
          ).tap(&:certificate)
        end

        def stage!(tenant:, algorithm: tenant.signing_algorithm)
          generate!(tenant: tenant, activate: false, algorithm: algorithm)
        end

        def rotate!(tenant:, algorithm: tenant.signing_algorithm)
          stage!(tenant: tenant, algorithm: algorithm).activate!
        end

        def jwk_for(pkey, kid, algorithm = RSA)
          held = { "use" => "sig", "alg" => algorithm, "kid" => kid }

          if algorithm == POST_QUANTUM
            held.merge(MlDsa.jwk(pkey))
          elsif CURVES.key?(algorithm)
            _, curve, size = CURVES[algorithm]
            point = pkey.public_key.to_bn(:uncompressed).to_s(2)

            held.merge(
              "kty" => "EC",
              "crv" => curve,
              "x" => Base64.urlsafe_encode64(point[1, size], padding: false),
              "y" => Base64.urlsafe_encode64(point[1 + size, size], padding: false)
            )
          else
            held.merge(
              "kty" => "RSA",
              "n" => Base64.urlsafe_encode64(pkey.n.to_s(2), padding: false),
              "e" => Base64.urlsafe_encode64(pkey.e.to_s(2), padding: false)
            )
          end
        end
      end

      def private_key
        @private_key ||= OpenSSL::PKey.read(private_pem)
      end

      def certificate
        @certificate ||= if certificate_pem.present?
          OpenSSL::X509::Certificate.new(certificate_pem)
        else
          self_signed.tap { |issued| update_column(:certificate_pem, issued.to_pem) }
        end
      end

      def bits
        private_key.n.num_bits if algorithm == RSA
      end

      def sign(claims, typ: "JWT")
        JWT.encode(claims, private_key, algorithm, kid: kid, typ: typ)
      end

      def activate!
        transaction do
          update!(activated_at: Time.current)
          self.class.active.signing(algorithm).where.not(id: id).update_all(retired_at: OVERLAP.from_now)
        end

        self
      end

      def staged?
        activated_at.nil? && retired_at.nil?
      end

      def active?
        activated_at.present? && retired_at.nil?
      end

      def retired?
        retired_at.present? && retired_at <= Time.current
      end

      private

        def self_signed
          name = OpenSSL::X509::Name.new([ [ "CN", "#{tenant.subdomain} masks" ], [ "O", tenant.name.to_s.presence || tenant.subdomain ] ])

          OpenSSL::X509::Certificate.new.tap do |certificate|
            certificate.version = 2
            certificate.serial = OpenSSL::BN.new(Digest::SHA256.hexdigest(kid)[0, 30], 16)
            certificate.subject = name
            certificate.issuer = name
            certificate.public_key = OpenSSL::PKey.read(private_key.public_to_pem)
            certificate.not_before = (activated_at || created_at || Time.current) - 1.day
            certificate.not_after = certificate.not_before + 10.years
            certificate.sign(private_key, (OpenSSL::Digest.new("SHA256") unless algorithm == POST_QUANTUM))
          end
        end
    end
  end
end
