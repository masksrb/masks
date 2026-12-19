module Masks
  module Server
    require "test_helper"

    class DeclaredCommandTest < ActiveSupport::TestCase
      setup { within { EventStream.create!(key: "siem", name: "SIEM", url: "https://siem.example/in", secret: "the-signing-secret-of-the-stream") } }

      def run!(*arguments, input: "")
        out, err = StringIO.new, StringIO.new
        code = Declared::Command.run(arguments, input: StringIO.new(input), out: out, err: err)

        [ code, out.string, err.string ]
      end

      test "an operator exports a tenant to a private new file and imports it into another" do
        Dir.mktmpdir do |folder|
          file = File.join(folder, "tenant.yml")
          code, = run!("export", "--tenant", @tenant.subdomain, "--with-secrets", file)

          assert_equal 0, code
          assert_equal 0o600, File.stat(file).mode & 0o777
          assert within { Event.exists?(action: Event::TENANT_EXPORTED) }
          assert_equal 1, run!("export", "--tenant", @tenant.subdomain, file).first

          code, said, = run!("import", "--tenant", other_tenant.subdomain, file)
          assert_equal 0, code
          assert_match "adds event streams siem", said
          assert_match "--apply", said
          assert_equal 0, within(other_tenant) { EventStream.count }

          run!("import", "--tenant", other_tenant.subdomain, "--apply", file)
          assert_equal "the-signing-secret-of-the-stream", within(other_tenant) { EventStream.find_by!(key: "siem").secret }
        end
      end

      test "it names what is missing and the variable the file reads it from" do
        _, text, = run!("export", "--tenant", @tenant.subdomain)
        refute_includes text, "the-signing-secret-of-the-stream"

        _, said, = run!("import", "--tenant", other_tenant.subdomain, "-", input: text)
        assert_match "missing event stream siem: secret, which the file reads from TENANT_STREAM_SIEM_SECRET", said
      end

      test "it asks for a tenant, a command, and flags it knows" do
        other_tenant
        assert_match "--tenant", run!("export").last
        assert_match "no tenant called nobody", run!("export", "--tenant", "nobody").last
        [ [], [ "import" ], [ "export", "--apply" ], [ "import", "--with-secrets", "x" ], [ "export", "--tenant" ] ].each do |arguments|
          assert_equal 64, run!(*arguments).first
        end
      end
    end
  end
end
