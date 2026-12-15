module Masks
  module Server
    require "test_helper"

    class MlDsaTest < ActiveSupport::TestCase
      test "an ML-DSA-65 signature checks only against an ML-DSA-65 key" do
        rsa = OpenSSL::PKey::RSA.generate(2048)
        ec = OpenSSL::PKey::EC.generate("prime256v1")
        ml_dsa = MlDsa.generate
        algorithm = MlDsa.new

        assert algorithm.verify(data: "data", signature: ml_dsa.sign(nil, "data"), verification_key: ml_dsa)
        assert_not algorithm.verify(data: "data", signature: rsa.sign("SHA256", "data"), verification_key: rsa)
        assert_not algorithm.verify(data: "data", signature: ec.sign("SHA256", "data"), verification_key: ec)
      end

      test "a passkey key of another ML-DSA size is refused as an unknown key" do
        ml_dsa = MlDsa.generate
        held = MlDsa::CoseKey.from_pkey(ml_dsa)

        assert_equal MlDsa::COSE_ALGORITHM, COSE::Key.deserialize(held.serialize).alg
        assert_equal ml_dsa.raw_public_key, COSE::Key.deserialize(held.serialize).to_pkey.raw_public_key

        held.alg = -48
        assert_raises(COSE::UnknownKeyType) { COSE::Key.deserialize(held.serialize) }
      end

      test "a passkey signature checks through webauthn" do
        ml_dsa = MlDsa.generate
        stored = WebAuthn::PublicKey.deserialize(MlDsa::CoseKey.from_pkey(ml_dsa).serialize)

        assert stored.verify(ml_dsa.sign(nil, "signed"), "signed")
        assert_not stored.verify(ml_dsa.sign(nil, "signed"), "other")
      end
    end
  end
end
