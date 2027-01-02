module Masks
  module Rails
    module Seal
      def self.with(secret, salt:, info:)
        ActiveSupport::MessageEncryptor.new(
          OpenSSL::KDF.hkdf(secret.to_s, salt: salt.to_s, info: info, length: 32, hash: "SHA256"),
          cipher: "aes-256-gcm", serializer: ActiveSupport::MessageEncryptor::NullSerializer, url_safe: true
        )
      end
    end
  end
end
