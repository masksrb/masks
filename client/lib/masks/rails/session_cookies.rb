require "zlib"

module Masks
  module Rails
    class SessionCookies
      class Overflow < Masks::Client::Error; end

      VERSION = "v2".freeze
      PIECE = 3800
      PIECES = 8
      PURPOSE = "masks session cookie".freeze
      UNPACKED = PIECE * PIECES * 8

      class << self
        def seal(held, bound)
          "#{VERSION}.#{encryptor(bound).encrypt_and_sign(Zlib::Deflate.deflate(JSON.generate(held)))}"
        end

        def open(value, bound)
          version, sealed = value.to_s.split(".", 2)

          return nil unless version == VERSION && sealed.present?

          held = JSON.parse(inflated(encryptor(bound).decrypt_and_verify(sealed)))

          held.is_a?(Hash) ? held : nil
        rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, Zlib::Error, JSON::ParserError
          nil
        end

        def key
          ::Rails.application.key_generator.generate_key(PURPOSE, 32)
        end

        private

          def encryptor(bound)
            Seal.with(key, salt: bound, info: PURPOSE)
          end

          def inflated(packed)
            inflater = Zlib::Inflate.new
            held = +""

            inflater.inflate(packed) do |chunk|
              held << chunk
              raise Zlib::DataError, "the session cookie unpacks to more than #{UNPACKED} bytes" if held.bytesize > UNPACKED
            end

            inflater.finish
            held
          ensure
            inflater&.close
          end
      end

      def initialize(request, key)
        @request = request
        @key = key
      end

      def read
        bound = session[@key]
        value = pieces.join

        return nil if value.empty?

        held = self.class.open(value, bound) if bound.is_a?(String)

        clear_pieces if held.nil?
        held
      end

      def write(held)
        bound = session[@key]
        bound = session[@key] = SecureRandom.hex(32) unless bound.is_a?(String)
        value = self.class.seal(held, bound)
        written = value.scan(/.{1,#{PIECE}}/o)

        raise Overflow, "this session is #{value.bytesize} bytes, more than #{PIECES} cookies can hold" if written.size > PIECES

        written.each_with_index { |piece, index| jar[name(index)] = options.merge(value: piece) }
        (written.size...PIECES).each { |index| drop(name(index)) }
      end

      def clear
        session.delete(@key)
        clear_pieces
      end

      def name(index)
        base = @request.ssl? ? "__Host-#{@key}" : @key.to_s

        index.zero? ? base : "#{base}-#{index}"
      end

      private

        def session
          @request.session
        end

        def jar
          @request.cookie_jar
        end

        def pieces
          (0...PIECES).map { |index| jar[name(index)] }.take_while(&:present?)
        end

        def clear_pieces
          (0...PIECES).each { |index| drop(name(index)) }
        end

        def drop(named)
          jar.delete(named, path: "/", secure: @request.ssl?, same_site: :lax) if jar.key?(named)
        end

        def options
          lifetime = @request.session_options[:expire_after] if @request.respond_to?(:session_options)

          {
            path: "/", httponly: true, secure: @request.ssl?, same_site: :lax,
            expires: lifetime ? Time.now + lifetime : nil
          }.compact
        end
    end
  end
end
