module Masks
  module Server
    require "test_helper"

    class SshPublicKeyTest < ActiveSupport::TestCase
      def blob(*parts)
        parts.map { |part| [ part.bytesize ].pack("N") + part.b }.join
      end

      def line(type, *parts)
        "#{type} #{Base64.strict_encode64(blob(type, *parts))}"
      end

      def ed25519
        line("ssh-ed25519", "\x01".b * 32)
      end

      def mpint(number)
        bytes = number.to_s(2)
        bytes.getbyte(0) >= 0x80 ? "\0".b + bytes : bytes
      end

      def rsa(bits, exponent: 65_537)
        modulus = OpenSSL::BN.new((1 << (bits - 1)) + 1)
        line("ssh-rsa", mpint(OpenSSL::BN.new(exponent)), mpint(modulus))
      end

      def ecdsa(type, name, group)
        point = OpenSSL::PKey::EC.generate(group).public_key.to_octet_string(:uncompressed)
        line(type, name, point)
      end

      def refused(text)
        assert_raises(SshKey::Refused, text.to_s.first(60)) { SshPublicKey.parse(text) }.reason
      end

      test "each accepted kind is read, and its comment is left out of what is kept" do
        [ ed25519, rsa(2048), rsa(4096), ecdsa("ecdsa-sha2-nistp256", "nistp256", "prime256v1"),
          ecdsa("ecdsa-sha2-nistp384", "nistp384", "secp384r1"), ecdsa("ecdsa-sha2-nistp521", "nistp521", "secp521r1"),
          line("sk-ssh-ed25519@openssh.com", "\x01".b * 32, "ssh:") ].each do |text|
          held = SshPublicKey.parse("  #{text} ada@laptop\n")

          assert_equal text, held.to_s
          assert_equal "ada@laptop", held.comment
        end
      end

      test "the fingerprint is the one ssh-keygen prints" do
        skip "ssh-keygen is not installed" unless system("command -v ssh-keygen", out: File::NULL)

        Dir.mktmpdir do |dir|
          system("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "ada", "-f", "#{dir}/key", exception: true)
          text = File.read("#{dir}/key.pub")

          assert_includes IO.popen([ "ssh-keygen", "-lf", "#{dir}/key.pub" ], &:read), SshPublicKey.parse(text).fingerprint
          assert_equal "private", refused(File.read("#{dir}/key"))
        end
      end

      test "weak, unsafe, and broken keys are refused" do
        assert_equal "weak", refused(rsa(1024))
        assert_equal "weak", refused(rsa(2047))
        assert_equal "unreadable", refused(rsa(2048, exponent: 1))
        assert_equal "dsa", refused(line("ssh-dss", "x"))
        assert_equal "certificate", refused(line("ssh-ed25519-cert-v01@openssh.com", "x"))
        assert_equal "options", refused("command=\"/bin/sh\" #{ed25519}")
        assert_equal "options", refused("no-pty,from=\"10.0.0.1\" #{ed25519}")
        assert_equal "several", refused("#{ed25519}\n#{ed25519}")
        assert_equal "type", refused("hello there")
        assert_equal "unreadable", refused("")
        assert_equal "unreadable", refused("ssh-ed25519")
        assert_equal "unreadable", refused("ssh-ed25519 AAAA")
        assert_equal "unreadable", refused("ssh-rsa #{ed25519.split.last}")
        assert_equal "unreadable", refused(line("ssh-ed25519", "\x01".b * 31))
        assert_equal "unreadable", refused(line("ssh-ed25519", "\x01".b * 32, "extra"))
        assert_equal "unreadable", refused(line("ecdsa-sha2-nistp256", "nistp256", "\x04".b + ("\x01".b * 64)))
        assert_equal "unreadable", refused(line("ecdsa-sha2-nistp256", "nistp384", "\x04".b + ("\x01".b * 64)))
      end
    end
  end
end
