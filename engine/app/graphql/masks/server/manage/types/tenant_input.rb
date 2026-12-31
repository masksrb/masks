module Masks
  module Server
    module Manage
      module Types
        class TenantInput < GraphQL::Schema::InputObject
          description "The tenant's settings to change. A setting left out, or sent as null, stays as it is."

          argument :name, String, required: false
          argument :dynamic_client_scopes, [ String ], required: false
          argument :dynamic_registration, String, required: false
          argument :signing_algorithm, String, required: false, description: "RS256, ES384, or ES256 for the tokens the tenant signs. New RS256 keys are 4096-bit RSA, and ES384 keys use P-384. SAML always signs with RSA."
          argument :pkce_required, Boolean, required: false,
                                            description: "Whether every client has to send a PKCE code challenge. Off asks it only of public clients."
          argument :named_by, String, required: false
          argument :browsers_only, Boolean, required: false
          argument :blocked_agents, String, required: false
          argument :sign_in_policy, ID, required: false
          argument :suspend_after, Integer, required: false
          argument :delete_after, Integer, required: false
          argument :risky_networks, String, required: false,
                                            description: "Address ranges, one per line in CIDR form, that add to a sign-in's risk score."
          argument :event_retention_days, Integer, required: false,
                                                   description: "Days to keep events, from 30 to 2555. Zero keeps the default of 180."

          argument :ldap_enabled, Boolean, required: false,
                                         description: "Whether the LDAP directory answers for this tenant."
          argument :ldap_password_only, Boolean, required: false,
                                                 description: "Lets a password alone bind to LDAP for accounts that would otherwise need a second factor."
          argument :ldap_posix, Boolean, required: false,
                                         description: "Serves actors and groups over LDAP as Linux accounts, with numeric ids and SSH keys."

          argument :accent_color, String, required: false,
                   description: "A color such as #3355aa for buttons and headings on sign-in and account pages. Empty goes back to masks' own."

          argument :background_color, String, required: false,
                   description: "A color such as #3355aa for the page behind the sheet on sign-in and account pages, in light mode and dark mode. Empty goes back to the accent color."

          argument :key_rotation_days, Integer, required: false,
                   description: "Days between scheduled signing key rotations, from 7 to 365. Zero leaves rotation to a manager."

          argument :invitation_lifetime, Integer, required: false,
                   description: "Seconds an invitation to an account stays valid, from an hour to 30 days. Zero goes back to 7 days."
          argument :organization_invitation_lifetime, Integer, required: false,
                   description: "Seconds an invitation to an organization stays open after it was last sent, from an hour to 30 days. Zero goes back to 14 days."
          argument :password_reset_lifetime, Integer, required: false,
                   description: "Seconds a password reset link stays valid, from 5 minutes to a day. Zero goes back to 30 minutes."
          argument :email_verification_lifetime, Integer, required: false,
                   description: "Seconds an email confirmation link stays valid, from an hour to 14 days. Zero goes back to 2 days."
        end
      end
    end
  end
end
