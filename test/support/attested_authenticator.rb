module Masks
  module Server
    require_relative "fake_authenticator"

    class AttestedAuthenticator < FakeAuthenticator
      KEY = "11111111-2222-4333-8444-555555555555".freeze
      OTHER = "99999999-2222-4333-8444-555555555555".freeze

      class Maker
        attr_reader :certificate

        def initialize(name = "Maker Root")
          @key = OpenSSL::PKey::EC.generate("prime256v1")
          @certificate = issue(OpenSSL::X509::Name.parse("/CN=#{name}"), @key, authority: true)
        end

        def attestation(aaguid)
          key = OpenSSL::PKey::EC.generate("prime256v1")
          subject = OpenSSL::X509::Name.new([ %w[C US], %w[O Maker], [ "OU", "Authenticator Attestation" ], %w[CN Batch] ])

          [ key, issue(subject, key, authority: false, aaguid: aaguid) ]
        end

        def encoded
          Base64.strict_encode64(certificate.to_der)
        end

        private

          def issue(subject, key, authority:, aaguid: nil)
            OpenSSL::X509::Certificate.new.tap do |cert|
              cert.version = 2
              cert.serial = SecureRandom.random_number(2**64)
              cert.subject = subject
              cert.issuer = certificate&.subject || subject
              cert.public_key = key
              cert.not_before = 1.day.ago
              cert.not_after = 1.year.from_now
              cert.add_extension(OpenSSL::X509::ExtensionFactory.new.create_extension("basicConstraints", authority ? "CA:TRUE" : "CA:FALSE", authority))

              if aaguid
                raw = OpenSSL::ASN1::OctetString.new([ aaguid.delete("-") ].pack("H*")).to_der
                cert.add_extension(OpenSSL::X509::Extension.new("1.3.6.1.4.1.45724.1.1.4", raw, false))
              end

              cert.sign(@key, "SHA256")
            end
          end
      end

      def initialize(origin, maker: nil, aaguid: KEY, certified: aaguid)
        super(origin)
        @maker = maker
        @aaguid = aaguid
        @certified = certified
      end

      def register(options, **)
        super.tap do |made|
          object = CBOR.decode(Base64.urlsafe_decode64(made["response"]["attestationObject"]))
          data = object["authData"].b
          data[37, 16] = [ @aaguid.delete("-") ].pack("H*")
          signed = data + Digest::SHA256.digest(Base64.urlsafe_decode64(made["response"]["clientDataJSON"]))

          made["response"]["attestationObject"] = Base64.urlsafe_encode64(CBOR.encode(object.merge("authData" => data, **statement(signed))), padding: false)
        end
      end

      private

        def statement(signed)
          return {} if @maker.nil?

          key, certificate = @maker.attestation(@certified)

          { "fmt" => "packed", "attStmt" => { "alg" => -7, "sig" => key.sign("SHA256", signed), "x5c" => [ certificate.to_der ] } }
        end
    end
  end
end
