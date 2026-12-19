module Masks
  module Server
    class SshPublicKey
      LONGEST = 8192
      ED25519 = "ssh-ed25519".freeze
      RSA = "ssh-rsa".freeze
      DSA = "ssh-dss".freeze
      SK_ED25519 = "sk-ssh-ed25519@openssh.com".freeze
      SK_ECDSA = "sk-ecdsa-sha2-nistp256@openssh.com".freeze
      CURVES = {
        "ecdsa-sha2-nistp256" => [ "nistp256", "prime256v1", 65 ],
        "ecdsa-sha2-nistp384" => [ "nistp384", "secp384r1", 97 ],
        "ecdsa-sha2-nistp521" => [ "nistp521", "secp521r1", 133 ]
      }.freeze
      TYPES = [ ED25519, RSA, SK_ED25519, SK_ECDSA, *CURVES.keys ].freeze
      RSA_BITS = (2048..16_384)

      class Reader
        def initialize(bytes)
          @bytes = bytes
          @position = 0
        end

        def string
          length = take(4).unpack1("N")

          take(length)
        end

        def integer
          bytes = string
          raise SshKey::Refused, :unreadable if bytes.empty? || bytes.getbyte(0) >= 0x80
          raise SshKey::Refused, :unreadable if bytes.getbyte(0).zero? && (bytes.bytesize == 1 || bytes.getbyte(1) < 0x80)

          OpenSSL::BN.new(bytes, 2)
        end

        def finish!
          raise SshKey::Refused, :unreadable unless @position == @bytes.bytesize
        end

        private

          def take(length)
            raise SshKey::Refused, :unreadable if length > @bytes.bytesize - @position

            @bytes.byteslice(@position, length).tap { @position += length }
          end
      end

      attr_reader :type, :blob, :comment

      def self.parse(text)
        held = text.to_s.strip

        raise SshKey::Refused, :unreadable if held.empty? || held.bytesize > LONGEST || !held.valid_encoding?
        raise SshKey::Refused, :private if held.match?(/PRIVATE KEY|PuTTY-User-Key-File/i)
        raise SshKey::Refused, :several if held.match?(/[\r\n]/)

        type, encoded, comment = held.split(/[ \t]+/, 3)

        raise SshKey::Refused, :dsa if type == DSA
        raise SshKey::Refused, :certificate if type.match?(/-cert-v\d+@openssh\.com\z/)
        raise SshKey::Refused, (options?(held) ? :options : :type) unless TYPES.include?(type)

        new(type, encoded, comment)
      end

      def self.options?(text)
        text.match?(/(?:\A|[ \t])(?:ssh-|ecdsa-sha2-|sk-)[\w@.-]+[ \t]+AAAA/)
      end
      private_class_method :options?

      def initialize(type, encoded, comment)
        @type = type
        @blob = Base64.strict_decode64(encoded.to_s)
        @comment = comment.to_s.gsub(/[[:cntrl:]]/, "").strip.first(SshKey::NAME_LIMIT)

        check!
      rescue ArgumentError
        raise SshKey::Refused, :unreadable
      end

      def to_s
        "#{type} #{Base64.strict_encode64(blob)}"
      end

      def fingerprint
        "SHA256:#{Base64.strict_encode64(OpenSSL::Digest::SHA256.digest(blob)).delete('=')}"
      end

      private

        def check!
          reader = Reader.new(blob)

          raise SshKey::Refused, :unreadable unless reader.string == type

          case type
          when ED25519 then ed25519!(reader)
          when RSA then rsa!(reader)
          when SK_ED25519
            ed25519!(reader)
            application!(reader)
          when SK_ECDSA
            point!(reader, *CURVES.fetch("ecdsa-sha2-nistp256"))
            application!(reader)
          else point!(reader, *CURVES.fetch(type))
          end

          reader.finish!
        end

        def ed25519!(reader)
          raise SshKey::Refused, :unreadable unless reader.string.bytesize == 32
        end

        def rsa!(reader)
          exponent = reader.integer
          modulus = reader.integer

          raise SshKey::Refused, :weak if modulus.num_bits < RSA_BITS.min
          raise SshKey::Refused, :unreadable if modulus.num_bits > RSA_BITS.max || !modulus.odd?
          raise SshKey::Refused, :unreadable if exponent < 3 || !exponent.odd? || exponent.num_bits > 64
        end

        def point!(reader, name, group, length)
          raise SshKey::Refused, :unreadable unless reader.string == name

          point = reader.string
          raise SshKey::Refused, :unreadable unless point.bytesize == length && point.getbyte(0) == 4

          curve = OpenSSL::PKey::EC::Group.new(group)
          raise SshKey::Refused, :unreadable unless OpenSSL::PKey::EC::Point.new(curve, OpenSSL::BN.new(point, 2)).on_curve?
        rescue OpenSSL::PKey::EC::Point::Error
          raise SshKey::Refused, :unreadable
        end

        def application!(reader)
          raise SshKey::Refused, :unreadable unless reader.string.match?(/\Assh:[[:graph:]]*\z/)
        end
    end
  end
end
