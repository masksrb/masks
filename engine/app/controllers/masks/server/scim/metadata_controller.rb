module Masks
  module Server
    module Scim
      class MetadataController < ApplicationController
        include ScimEndpoint

        def service_provider_config
          scim({
            "schemas" => [ Scim::SERVICE_PROVIDER_CONFIG ],
            "documentationUri" => "#{::Rails.configuration.masks.docs_url}/build/sso-saml/#provisioning",
            "patch" => { "supported" => true },
            "bulk" => { "supported" => true, "maxOperations" => Scim::Bulk::MAX_OPERATIONS, "maxPayloadSize" => Scim::Bulk::MAX_PAYLOAD },
            "filter" => { "supported" => true, "maxResults" => Scim::MAX_RESULTS },
            "changePassword" => { "supported" => true },
            "sort" => { "supported" => false },
            "etag" => { "supported" => true },
            "authenticationSchemes" => [
              {
                "type" => "oauthbearertoken",
                "name" => "Bearer token",
                "description" => "A provisioning token a manager issued, or an access token carrying #{Scopes::SCIM}",
                "primary" => true
              }
            ],
            "meta" => { "resourceType" => "ServiceProviderConfig", "location" => "#{scim_base}/ServiceProviderConfig" }
          })
        end

        def resource_types
          scim(listed([ user_type, group_type ]))
        end

        def resource_type
          found = { "User" => user_type, "Group" => group_type }[params[:id]]

          raise Scim::Error.new(:not_found, "only User and Group are provisioned here") if found.nil?

          scim(found)
        end

        def schemas
          scim(listed([ user_schema, group_schema, fields_schema ].compact))
        end

        def schema
          found = { Scim::USER => user_schema, Scim::GROUP => group_schema, Scim::FIELDS => fields_schema }[params[:id]]

          raise Scim::Error.new(:not_found, "that schema is not one this server speaks") if found.nil?

          scim(found)
        end

        private

          def user_type
            {
              "schemas" => [ Scim::RESOURCE_TYPE ], "id" => "User", "name" => "User", "endpoint" => "/Users",
              "schema" => Scim::USER,
              "schemaExtensions" => ([ { "schema" => Scim::FIELDS, "required" => false } ] if directory.fields.any?),
              "meta" => { "resourceType" => "ResourceType", "location" => "#{scim_base}/ResourceTypes/User" }
            }.compact
          end

          def group_type
            {
              "schemas" => [ Scim::RESOURCE_TYPE ], "id" => "Group", "name" => "Group", "endpoint" => "/Groups",
              "description" => "One role in the organization the token provisions for",
              "schema" => Scim::GROUP,
              "meta" => { "resourceType" => "ResourceType", "location" => "#{scim_base}/ResourceTypes/Group" }
            }
          end

          def group_schema
            {
              "schemas" => [ Scim::SCHEMA ], "id" => Scim::GROUP, "name" => "Group",
              "attributes" => [
                attribute("displayName", required: true, uniqueness: "server", mutability: "immutable"),
                { "name" => "members", "type" => "complex", "multiValued" => true, "required" => false,
                  "mutability" => "readWrite", "returned" => "default",
                  "subAttributes" => [
                    attribute("value", mutability: "immutable"),
                    attribute("display", mutability: "readOnly"),
                    { "name" => "$ref", "type" => "reference", "referenceTypes" => [ "User" ], "mutability" => "immutable" },
                    attribute("type", mutability: "immutable")
                  ] }
              ],
              "meta" => { "resourceType" => "Schema", "location" => "#{scim_base}/Schemas/#{Scim::GROUP}" }
            }
          end

          def fields_schema
            return nil if directory.fields.empty?

            {
              "schemas" => [ Scim::SCHEMA ], "id" => Scim::FIELDS, "name" => "Profile fields",
              "attributes" => directory.fields.map do |field|
                attribute(field.key).merge({ "multiValued" => field.multiple?, "description" => field.description || field.name })
              end,
              "meta" => { "resourceType" => "Schema", "location" => "#{scim_base}/Schemas/#{Scim::FIELDS}" }
            }
          end

          def user_schema
            {
              "schemas" => [ Scim::SCHEMA ], "id" => Scim::USER, "name" => "User",
              "attributes" => [
                attribute("userName", required: true, uniqueness: "server"),
                attribute("externalId", uniqueness: "server", case_exact: true),
                attribute("displayName"),
                { "name" => "name", "type" => "complex", "multiValued" => false, "required" => false,
                  "subAttributes" => %w[formatted givenName familyName middleName].map { |part| attribute(part) } },
                attribute("profileUrl"),
                attribute("locale"),
                attribute("timezone"),
                attribute("password", mutability: "writeOnly", returned: "never"),
                { "name" => "active", "type" => "boolean", "multiValued" => false, "required" => false,
                  "mutability" => "readWrite", "returned" => "default" },
                multi("emails"), multi("phoneNumbers"), multi("photos")
              ],
              "meta" => { "resourceType" => "Schema", "location" => "#{scim_base}/Schemas/#{Scim::USER}" }
            }
          end

          def attribute(name, required: false, uniqueness: "none", case_exact: false, mutability: "readWrite", returned: "default")
            { "name" => name, "type" => "string", "multiValued" => false, "required" => required, "caseExact" => case_exact,
              "mutability" => mutability, "returned" => returned, "uniqueness" => uniqueness }
          end

          def multi(name)
            { "name" => name, "type" => "complex", "multiValued" => true, "required" => false,
              "subAttributes" => [ attribute("value"), attribute("type"), { "name" => "primary", "type" => "boolean" } ] }
          end
      end
    end
  end
end
