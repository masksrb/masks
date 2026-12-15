module Masks
  module Server
    require "test_helper"
    require "prism"

    class EventNotesTest < ActiveSupport::TestCase
      LOCALES = %i[en de es fr].freeze
      COLUMNS = %w[actor by client device ip_address user_agent organization].freeze

      def notes(action = "session.started", client: nil, **details)
        EventNotes.new(Event.new(action: action, client: client, details: details.deep_stringify_keys)).to_a
      end

      def recorded_keys
        Dir[Engine.root.join("{app,lib}/**/*.rb")].each_with_object(Set.new) do |file, keys|
          nodes = [ Prism.parse_file(file).value ]

          while (node = nodes.pop)
            if recording?(node)
              node.arguments&.arguments&.grep(Prism::KeywordHashNode)&.each do |hash|
                hash.elements.grep(Prism::AssocNode).each { |pair| keys << pair.key.slice.delete(":") }
              end
            end

            nodes.concat(node.compact_child_nodes)
          end
        end - COLUMNS - EventNotes::UNLABELED
      end

      def recording?(node)
        return false unless node.is_a?(Prism::CallNode)

        (node.name == :record! && node.receiver&.slice.to_s.end_with?("Event")) || (node.name == :audit! && node.receiver.nil?)
      end

      test "every action has a label in every language" do
        LOCALES.each do |locale|
          missing = Event::ACTIONS.reject { |action| I18n.exists?("events.actions.#{action}", locale) }

          assert_empty missing, "#{locale} has no label for these actions"
        end
      end

      test "every detail the audit log records has a label in every language" do
        keys = recorded_keys

        assert_operator keys.size, :>, 50, "the scan for Event.record! found too few keys to trust"

        LOCALES.each do |locale|
          missing = keys.reject { |key| I18n.exists?("events.details.#{key}", locale) }

          assert_empty missing.sort, "#{locale} has no label for these details"
        end
      end

      test "a sign-in names its methods and leaves out the ones every sign-in has" do
        assert_equal [ "Signed in with: a password and a one-time code" ], notes(amr: %w[pwd otp mfa])
        assert_equal [ "Signed in with: a passkey" ], notes(amr: %w[swk user mfa])
      end

      test "times, ids, kinds, and flags read as words" do
        assert_equal [ "Expires: December 13, 2026 18:06" ], notes(expires_at: "2026-12-13T18:06:01Z")
        assert_equal [ "Enrolled by: 1d8ccb2e…" ], notes(enrolled_by: "1d8ccb2e-c4f4-4450-8e2f-14c55c0beec6")
        assert_equal [ "Kind: refresh token", "Revoked: 1" ], notes(kind: "masks/server/refresh_token", revoked: 1)
        assert_equal [ "Registered by the app: yes" ], notes(dynamic: true)
        assert_equal [ "Factor: captcha" ], notes(factor: "captcha")
        assert_equal [ "Limit: sign-in attempts on one account" ], notes(limit: "account_attempt")
        assert_equal [ "Reason: already linked to another account" ], notes(reason: "already linked to another account")
      end

      test "a key without a label still reads, and exact values stay exact" do
        assert_equal [ "Some setting: on_hold" ], notes(some_setting: "on_hold")
        assert_equal [ "Scopes: openid and offline_access", "Group: site_admins" ], notes(scopes: %w[openid offline_access], group: "site_admins")
        assert_equal [ "Changed: given name and email" ], notes(changed: %w[given_name email])
      end

      test "empty details and a name the client already shows are left out" do
        client = Client.new(name: "xixo on iPhone")

        assert_equal [ "Scopes: openid and email" ], notes(client: client, name: "xixo on iPhone", scopes: %w[openid email], audience: [], from: nil)
      end

      test "a health event says the check and what it found" do
        assert_equal [ "Background jobs", "No job failed in the last day." ], notes("health.recovered", check: "jobs", summary: "none")
        assert_equal [ "Signing keys", "stale" ], notes("health.failing", check: "keys", summary: "stale")
      end

      test "each language words the same details" do
        I18n.with_locale(:de) do
          assert_equal [ "Angemeldet mit: einem Passwort" ], notes(amr: %w[pwd])
        end

        I18n.with_locale(:fr) do
          assert_equal [ "Connecté avec : un mot de passe" ], notes(amr: %w[pwd])
        end
      end
    end
  end
end
