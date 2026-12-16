module Masks
  module Server
    require "test_helper"

    class CrossTenantTest < ActionDispatch::IntegrationTest
      World = Struct.new(:tenant, :host, :manager, :member, :console, :registration, :tokens, :bearer, :cookie,
                         :secrets, keyword_init: true)

      FULL_SCOPES = "openid profile email offline_access masks:manage".freeze
      SKIPPED_PATHS = %r{\A/(up|metrics|themes/|manage(\(|\z)|\.well-known/(openid-configuration|oauth-authorization-server|jwks))}
      PRIVATE_COLUMNS = %w[email nickname uuid external_id].freeze
      IDENTIFYING_COLUMNS = %w[uuid key client_id kid public_id external_id domain email nickname].freeze
      REFUSED = "for a tenant other than the current one".freeze
      VOLATILE_COLUMNS = %w[updated_at last_seen_at].freeze
      SCALARS = { "String" => "probe", "ID" => "probe", "Int" => 1, "Float" => 1.0, "Boolean" => false,
                  "JSON" => {}, "ISO8601DateTime" => "2030-01-01T00:00:00Z" }.freeze

      setup do
        ::Rails.application.eager_load!

        @alpha = world(@tenant, "alpha")
        @bravo = world(other_tenant, "bravo")
        @scoped = ApplicationRecord.descendants.select { |model| model.include?(TenantScoped) && !model.abstract_class? }
        @bravo_records = within(@bravo.tenant) { @scoped.flat_map { |model| model.unscope(:order).map(&:attributes) } }
        @bravo_rows = snapshot(@bravo.tenant)
        @leaks = []
      end

      test "a manager of one tenant reaches nothing of another's through any route on their own host" do
        each_route do |verb, path, params_for_path|
          params_for_path.each do |filled|
            [ bearer_headers(@alpha), cookie_headers(@alpha) ].each do |headers|
              probe("#{verb} #{filled} on alpha", host: @alpha.host, sent: [ filled, bravo_params ]) do
                send(verb, filled, params: bravo_params, headers: headers)
              end
            end
          end
        end

        assert_no_leaks
      end

      test "one tenant's cookies, bearer tokens, and client credentials open nothing on another tenant's host" do
        each_route do |verb, path, params_for_path|
          params_for_path.each do |filled|
            [ bearer_headers(@alpha), cookie_headers(@alpha), client_headers(@alpha) ].each do |headers|
              probe("#{verb} #{filled} on bravo", host: @bravo.host, sent: [ filled, alpha_params ], private_only: true) do
                send(verb, filled, params: alpha_params, headers: headers)
              end
            end
          end
        end

        assert_no_leaks
      end

      test "every manage API field and mutation refuses another tenant's identifiers" do
        each_operation do |kind, field|
          identifier_arguments(field).flat_map { |path, argument| identifiers_for(argument).map { |value| [ path, value ] } }.each do |path, value|
            query = operation(kind, field, path => value)

            probe("#{kind} #{field.graphql_name} #{path.join('.')}=#{value}", host: @alpha.host, sent: [ value ]) do
              post "/manage/graphql", params: { query: query }.to_json, headers: json_headers(bearer_headers(@alpha))
            end
          end
        end

        assert_no_leaks
      end

      test "one tenant's manage token reads nothing on another tenant's manage API" do
        each_operation do |kind, field|
          next if kind == :mutation && identifier_arguments(field).empty?

          probe("#{kind} #{field.graphql_name} on bravo", host: @bravo.host, sent: [], private_only: true) do
            post "/manage/graphql", params: { query: operation(kind, field) }.to_json, headers: json_headers(bearer_headers(@alpha))
          end
        end

        assert_no_leaks
      end

      test "one tenant's SCIM token reaches nothing of another's" do
        scim_paths.each do |path|
          %i[get put patch delete].each do |verb|
            probe("SCIM #{verb} #{path} on alpha", host: @alpha.host, sent: [ path ]) do
              send(verb, path, params: { schemas: [], Operations: [] }.to_json, headers: scim_headers(@alpha))
            end
          end

          probe("SCIM get #{path} on bravo", host: @bravo.host, sent: [ path ], private_only: true) do
            get path, headers: scim_headers(@alpha)
          end
        end

        assert_no_leaks
      end

      private

        def world(tenant, prefix)
          host! host_for(tenant)

          manager = create_actor(tenant, nickname: "#{prefix}-boss", email: "#{prefix}-boss@example.invalid", scopes: FULL_SCOPES)
          member = create_actor(tenant, nickname: "#{prefix}-member", email: "#{prefix}-member@example.invalid", otp: false)
          console = create_client(tenant, name: "#{prefix} console", allowed_scopes: FULL_SCOPES, approved_at: Time.current,
                                          grant_types: [ "authorization_code", "refresh_token" ])
          registration = approve!(register(tenant), tenant)
          tokens = access_token_for(actor: member, registration: registration)

          reset!
          host! host_for(tenant)
          bearer = manage_bearer(manager, console)
          cookie = cookies.to_hash.map { |name, value| "#{name}=#{value}" }.join("; ")
          reset!

          secrets = within(tenant) { plant(tenant, prefix, manager, member, registration) }

          World.new(tenant: tenant, host: host_for(tenant), manager: manager, member: member, console: console,
                    registration: registration, tokens: tokens, bearer: bearer, cookie: cookie,
                    secrets: secrets + [ bearer, registration["client_secret"], registration["registration_access_token"],
                                         *tokens.values_at("access_token", "refresh_token", "id_token") ].compact)
        end

        def plant(tenant, prefix, manager, member, registration)
          nas = Client.create!(name: "#{prefix} nas", client_id: "#{prefix}-nas", redirect_uris: [ OidcFlow::REDIRECT_URI ],
                               token_endpoint_auth_method: "none", approved_at: Time.current, app_passwords: true)
          group = Group.create!(key: "#{prefix}-team", name: "#{prefix} team")
          group.add!(member)
          organization = Organization.create!(key: "#{prefix}-org", name: "#{prefix} org")
          organization.memberships.create!(actor: member, role: "owner")
          SignInPolicy.create!(key: "#{prefix}-policy", name: "#{prefix} policy", signup: true, second_factors: [ "backup_codes" ])
          EventStream.create!(key: "#{prefix}-stream", name: "#{prefix} stream", url: "https://#{prefix}.example.com/ssf")
          DomainClaim.create!(domain: "#{prefix}.example")
          Passkey.create!(actor: member, external_id: "#{prefix}-passkey", public_key: "key", sign_count: 0, user_verified: false)
          invited = Actor.create!(nickname: "#{prefix}-invited", email: "#{prefix}-invited@example.invalid")

          [
            AppPassword.issue!(actor: member, client: nas, name: "#{prefix} nas").secret,
            ProvisioningToken.issue!(label: "#{prefix} scim", by: manager).secret,
            Invitation.open!(actor: invited).secret
          ]
        end

        def each_route
          Engine.routes.routes.each do |route|
            path = route.path.spec.to_s.gsub(/\([^()]*\)/, "")
            next if route.verb.blank? || path.match?(SKIPPED_PATHS)

            route.verb.split("|").each do |verb|
              yield verb.downcase.to_sym, path, fill(path)
            end
          end
        end

        def fill(path)
          path.scan(/[:*](\w+)/).flatten.reduce([ path ]) do |paths, name|
            paths.flat_map { |held| candidates_for(name).map { |value| held.sub(/[:*]#{name}/, CGI.escape(value.to_s)) } }
          end
        end

        def candidates_for(name)
          case name
          when "client_id", "machine" then values("client_id")
          when "uuid" then values("uuid")
          when "key" then values("key")
          when "token" then @bravo.secrets
          when "id" then values("uuid") + bravo_ids
          when "channel" then %w[email phone]
          when "factor" then %w[email sms]
          else %w[probe]
          end
        end

        def bravo_ids
          @bravo_records.map { |row| row["id"].to_s }.uniq
        end

        def values(column)
          @bravo_records.filter_map { |row| row[column].presence&.to_s }.uniq
        end

        def identifiers_for(argument)
          case argument.graphql_name
          when "key", "providerKey" then values("key")
          when "clientId", "client" then values("client_id") + values("uuid")
          when "email" then values("email")
          when "nickname" then values("nickname")
          when "kid" then values("kid")
          when "id", "ids", "afterId" then values("uuid") + bravo_ids
          else values("uuid") + values("key")
          end.uniq
        end

        def bravo_params
          @bravo_params ||= {
            client_id: @bravo.registration["client_id"], client_secret: @bravo.registration["client_secret"],
            token: @bravo.tokens["refresh_token"], refresh_token: @bravo.tokens["refresh_token"],
            id_token_hint: @bravo.tokens["id_token"], subject_token: @bravo.tokens["access_token"],
            login_hint: @bravo.member.email, identifier: @bravo.member.nickname, email: @bravo.member.email,
            uuid: @bravo.member.uuid, key: "bravo-org", organization: "bravo-org", provider: "bravo-idp",
            grant_type: "refresh_token", event: "identify"
          }
        end

        def alpha_params
          @alpha_params ||= {
            client_id: @alpha.registration["client_id"], client_secret: @alpha.registration["client_secret"],
            token: @alpha.tokens["refresh_token"], refresh_token: @alpha.tokens["refresh_token"],
            id_token_hint: @alpha.tokens["id_token"], subject_token: @alpha.tokens["access_token"],
            login_hint: @alpha.member.email, identifier: @alpha.member.nickname,
            grant_type: "refresh_token", event: "identify"
          }
        end

        def bearer_headers(world)
          { "HTTP_AUTHORIZATION" => "Bearer #{world.bearer}", "HTTP_COOKIE" => world.cookie }
        end

        def cookie_headers(world)
          { "HTTP_COOKIE" => world.cookie }
        end

        def client_headers(world)
          credentials = Base64.strict_encode64("#{world.registration['client_id']}:#{world.registration['client_secret']}")
          { "HTTP_AUTHORIZATION" => "Basic #{credentials}" }
        end

        def json_headers(headers)
          headers.merge("CONTENT_TYPE" => "application/json")
        end

        def scim_headers(world)
          { "CONTENT_TYPE" => Scim::MEDIA_TYPE, "HTTP_AUTHORIZATION" => "Bearer #{world.secrets[1]}" }
        end

        def scim_paths
          ids = values("uuid") + values("key") + values("external_id")
          [ "/scim/v2/Users", "/scim/v2/Groups" ] + ids.flat_map { |id| [ "/scim/v2/Users/#{id}", "/scim/v2/Groups/#{id}" ] }
        end

        def each_operation
          { query: ManageSchema.query, mutation: ManageSchema.mutation }.each do |kind, root|
            root.fields.each_value { |field| yield kind, field }
          end
        end

        def identifier_arguments(field, path = [], type = nil)
          (type || field).arguments.each_value.flat_map do |argument|
            inner = argument.type.unwrap
            here = path + [ argument.graphql_name ]

            if inner.kind.input_object?
              identifier_arguments(field, here, inner)
            elsif inner.graphql_name == "ID" || argument.graphql_name.match?(/\A(key|uuid|clientId|email|nickname|providerKey)\z/)
              [ [ here, argument ] ]
            else
              []
            end
          end
        end

        def operation(kind, field, overrides = {})
          arguments = literal_arguments(field, [], overrides)
          call = arguments.empty? ? field.graphql_name : "#{field.graphql_name}(#{arguments})"

          "#{kind} { #{call}#{selection(field.type.unwrap, 2)} }"
        end

        def literal_arguments(owner, path, overrides)
          owner.arguments.each_value.filter_map do |argument|
            here = path + [ argument.graphql_name ]
            value = argument_value(argument, here, overrides)

            "#{argument.graphql_name}: #{value}" unless value.nil?
          end.join(", ")
        end

        def argument_value(argument, path, overrides)
          inner = argument.type.unwrap
          list = argument.type.list?

          value =
            if overrides.key?(path)
              overrides[path].to_json
            elsif !argument.type.non_null? && overrides.keys.none? { |key| key[0, path.size] == path }
              nil
            elsif inner.kind.input_object?
              "{ #{literal_arguments(inner, path, overrides)} }"
            elsif inner.kind.enum?
              inner.values.keys.first
            elsif inner.graphql_name == "Upload"
              return nil
            else
              SCALARS.fetch(inner.graphql_name, "probe").to_json
            end

          value && list ? "[#{value}]" : value
        end

        def selection(type, depth)
          return "" unless type.kind.fields?
          return " { __typename }" if depth.zero?

          fields = type.fields.each_value.filter_map do |field|
            next if field.arguments.each_value.any? { |argument| argument.type.non_null? }

            inner = field.type.unwrap
            inner.kind.fields? ? "#{field.graphql_name}#{selection(inner, depth - 1)}" : field.graphql_name
          end

          " { __typename #{fields.join(' ')} }"
        end

        def probe(label, host:, sent:, private_only: false)
          reset!
          host! host
          ::Rails.cache.clear

          ActiveRecord::Base.transaction(requires_new: true, joinable: false) do
            begin
              yield
            rescue Tenancy::Crossed, Tenant::Elsewhere => e
              @leaks << "#{label}: #{e.class.name.demodulize}"
            rescue ActiveRecord::StatementInvalid => e
              @leaks << "#{label}: wrote to another tenant" if e.message.include?(REFUSED)
            rescue StandardError
              nil
            end

            inspect_response(label, sent, private_only)
            inspect_rows(label, grown: private_only)

            raise ActiveRecord::Rollback
          end
        ensure
          Tenancy.clear!
        end

        def inspect_response(label, sent, private_only)
          return unless @response

          seen = [ response.body, response.headers.to_h.to_s ].join("\n")
          given = sent.flatten.map { |item| item.is_a?(Hash) ? item.values.join(" ") : item.to_s }.join(" ")

          shown = markers(private_only).reject { |marker| given.include?(marker) }.select { |marker| seen.include?(marker) }

          @leaks << "#{label}: response shows #{shown.join(', ')}" if shown.any?
        end

        def inspect_rows(label, grown:)
          now = snapshot(@bravo.tenant)
          changed = @bravo_rows.keys.reject do |name|
            grown ? (rows(@bravo_rows[name]) - rows(now[name])).empty? : now[name] == @bravo_rows[name]
          end

          @leaks << "#{label}: changed #{changed.join(', ')}" if changed.any?
        rescue ActiveRecord::StatementInvalid
          nil
        end

        def rows(aggregate)
          JSON.parse(aggregate || "[]")
        end

        def markers(private_only)
          @markers ||= {}
          @markers[private_only] ||= begin
            columns = private_only ? PRIVATE_COLUMNS : IDENTIFYING_COLUMNS
            (columns.flat_map { |column| values(column) } + @bravo.secrets).select { |marker| distinctive?(marker) }.uniq
          end
        end

        def distinctive?(marker)
          marker.include?("bravo") || marker.length >= 20
        end

        def snapshot(tenant)
          ApplicationRecord.connection.execute("SET SESSION group_concat_max_len = 1073741824") if Dialect.mysql?

          within(tenant) { @scoped.map(&:name).zip(ApplicationRecord.connection.select_rows(snapshot_sql(tenant)).first).to_h }
        end

        def snapshot_sql(tenant)
          @snapshot_sql ||= "SELECT " + @scoped.map { |model| aggregate(model, tenant) }.join(", ")
        end

        def aggregate(model, tenant)
          connection = model.connection
          table = connection.quote_table_name(model.table_name)
          columns = (model.column_names - VOLATILE_COLUMNS).map { |column| connection.quote_column_name(column) }

          if Dialect.mysql?
            "(SELECT CONCAT('[', COALESCE(GROUP_CONCAT(JSON_ARRAY(#{columns.join(', ')}) ORDER BY id SEPARATOR ','), ''), ']') " \
              "FROM #{table} WHERE tenant_id = #{tenant.id})"
          elsif Dialect.sqlite?
            "(SELECT json_group_array(json_array(#{columns.map { |column| "quote(#{column})" }.join(', ')})) " \
              "FROM (SELECT * FROM #{table} WHERE tenant_id = #{tenant.id} ORDER BY id))"
          else
            "(SELECT json_agg(json_build_array(#{columns.join(', ')}) ORDER BY id) FROM #{table} WHERE tenant_id = #{tenant.id})::text"
          end
        end

        def assert_no_leaks
          assert_empty @leaks, "another tenant's data was reached:\n#{@leaks.uniq.first(40).join("\n")}"
        end
    end
  end
end
