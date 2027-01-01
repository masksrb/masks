Masks::Server::Engine.routes.draw do
  get "/.well-known/openid-configuration", to: "discovery#openid"
  get "/.well-known/oauth-authorization-server", to: "discovery#openid"
  get "/.well-known/jwks.json", to: "discovery#jwks"
  get "/.well-known/oauth-protected-resource(/*resource)", to: "discovery#resource"
  get "/.well-known/ssf-configuration", to: "signal_streams#configuration"
  get "/.well-known/webfinger", to: "discovery#webfinger"

  scope "/ssf", controller: :signal_streams, defaults: { format: :json } do
    get "/streams", action: :show
    post "/streams", action: :create
    match "/streams", action: :update, via: %i[patch put]
    delete "/streams", action: :destroy
    get "/status", action: :status
    post "/status", action: :update_status
    post "/verify", action: :verify
  end

  post "/ssf/events", to: "received_signals#create", as: :received_signals

  match "/authorize", to: "authorize#show", via: %i[get post], as: :authorize
  get "/authorize/refused", to: "authorize#refused", as: :authorize_refused
  post "/authorize/refused/access", to: "authorize#ask", as: :authorize_access_request
  post "/par", to: "pushed_authorizations#create", as: :pushed_authorization
  post "/device_authorization", to: "device_authorizations#create", as: :device_authorization

  get "/device", to: "device_verifications#show", as: :device_verification
  post "/device", to: "device_verifications#create", as: :device_code

  get "/themes/:digest.css", to: "themes#show", as: :theme, format: false,
                             constraints: { digest: /[0-9a-f]{32}/ }

  get "/login", to: "logins#show", as: :login
  post "/login", to: "logins#update"
  delete "/login", to: "logins#destroy"
  get "/login/provider/:key/callback", to: "logins#provider", as: :login_provider_callback
  post "/login/provider/:key/callback", to: "logins#posted_provider"
  get "/login/provider/:key/metadata", to: "provider_metadata#show", as: :login_provider_metadata
  match "/logout", to: "sessions#destroy", via: %i[get post delete], as: :logout

  match "/invite/:token", to: "links#invitation", as: :invitation, via: %i[get post]
  match "/reset/:token", to: "links#reset", as: :password_reset, via: %i[get post]
  get "/verify/:token", to: "links#verify", as: :email_verification

  delete "/account", to: "account#destroy", as: :account
  post "/account/export", to: "account_exports#create", as: :account_export
  patch "/account/notifications", to: "notifications#update", as: :account_notifications
  patch "/account/password", to: "passwords#update", as: :account_password
  patch "/account/profile", to: "profiles#update", as: :account_profile
  post "/account/verify", to: "verifications#create", as: :account_verification

  post "/account/passkeys/challenge", to: "passkeys#challenge", as: :passkey_challenge
  post "/account/passkeys", to: "passkeys#create", as: :passkeys
  delete "/account/passkeys/:id", to: "passkeys#destroy", as: :passkey
  patch "/account/passkeys/:id", to: "passkeys#update"

  post "/account/authenticator", to: "authenticator_apps#create", as: :account_authenticator
  delete "/account/authenticator", to: "authenticator_apps#destroy"
  post "/account/backup_codes", to: "backup_codes#create", as: :account_backup_codes

  scope constraints: { channel: Regexp.union(Masks::Server::Addresses::CHANNELS.keys) } do
    post "/account/addresses/:channel", to: "addresses#create", as: :account_address
    patch "/account/addresses/:channel", to: "addresses#update"
  end
  delete "/account/addresses/:channel", to: "addresses#destroy", constraints: { channel: "phone" }

  scope constraints: { factor: Regexp.union(Masks::Server::CodeFactors::FACTORS) } do
    post "/account/codes/:factor", to: "code_factors#create", as: :account_code_factor
    delete "/account/codes/:factor", to: "code_factors#destroy"
  end

  post "/account/approve", to: "sign_in_approvals#create", as: :account_approval
  patch "/account/approve", to: "sign_in_approvals#update"

  patch "/account/devices/:id", to: "devices#update", as: :device
  delete "/account/devices/:id", to: "devices#destroy"

  post "/account/avatar", to: "avatars#create", as: :account_avatar
  delete "/account/avatar", to: "avatars#destroy"

  delete "/account/apps/:client_id", to: "apps#destroy", as: :account_app
  post "/account/app_passwords", to: "app_passwords#create", as: :account_app_passwords
  delete "/account/app_passwords/:id", to: "app_passwords#destroy", as: :account_app_password
  post "/account/ssh_keys", to: "ssh_keys#create", as: :account_ssh_keys
  delete "/account/ssh_keys/:id", to: "ssh_keys#destroy", as: :account_ssh_key
  post "/account/connections", to: "connections#create", as: :account_connections
  delete "/account/connections/:id", to: "connections#detach", as: :account_connection
  delete "/account/delegations/:id", to: "delegations#destroy", as: :account_delegation

  scope constraints: { key: /[a-z0-9][a-z0-9-]*/ } do
    post "/account/organizations/:key/members", to: "organization_members#create", as: :account_organization_members
    patch "/account/organizations/:key/members/:id", to: "organization_members#update", as: :account_organization_member
    delete "/account/organizations/:key/members/:id", to: "organization_members#destroy"
    post "/account/organizations/:key/members/:id/resend", to: "organization_members#resend",
                                                           as: :account_organization_member_resend
    post "/account/organizations/:key/accept", to: "organization_members#accept", as: :account_organization_acceptance
    post "/account/organizations/:key/access/:id", to: "organization_access#create", as: :account_organization_access
    delete "/account/organizations/:key/access/:id", to: "organization_access#destroy"
  end

  scope constraints: { style: Regexp.union(Masks::Server::Avatars::STYLES), digest: /[0-9a-f]{16}/ } do
    get "/avatars/:uuid", to: "avatars#show", as: :avatar
    get "/avatars/:uuid/:style", to: "avatars#show", as: :styled_avatar
    get "/avatars/:uuid/:style/:digest", to: "avatars#show", as: :stamped_avatar
  end

  get "/logo", to: "tenant_logos#show", as: :tenant_logo
  get "/clients/:client_id/logo", to: "client_logos#show", as: :client_logo, constraints: { client_id: %r{[^/]+} }

  get "/handshake", to: "handshakes#show", as: :handshake
  post "/handshake", to: "handshakes#create"

  post "/token", to: "tokens#create"
  post "/revoke", to: "revocations#create"
  post "/session_transfer", to: "session_transfers#create"
  post "/approval_keys", to: "approval_keys#create"
  post "/signup", to: "signups#create"
  post "/organizations", to: "organizations#create"
  post "/introspect", to: "introspections#create"
  match "/userinfo", to: "userinfo#show", via: %i[get post]

  post "/register", to: "registrations#create"
  post "/enrollments", to: "enrollments#create", as: :enrollments
  delete "/enrollments/:machine", to: "enrollments#destroy", as: :enrollment
  get "/register/:client_id", to: "registrations#show", as: :registration
  put "/register/:client_id", to: "registrations#update"
  delete "/register/:client_id", to: "registrations#destroy"

  get "/saml/metadata", to: "saml#metadata", as: :saml_metadata
  match "/saml/sso", to: "saml#sso", via: %i[get post], as: :saml_sso
  match "/saml/slo", to: "saml#slo", via: %i[get post], as: :saml_slo
  get "/saml/resume", to: "saml#resume", as: :saml_resume
  get "/saml/refused", to: "saml#refused", as: :saml_refused
  get "/saml/initiate/:client_id", to: "saml#initiate", as: :saml_initiate

  get "/forward-auth", to: "forward_auth#check", as: :forward_auth
  get "/forward-auth/start", to: "forward_auth#start", as: :forward_auth_start
  get "/forward-auth/callback", to: "forward_auth#callback", as: :forward_auth_callback

  scope "/scim/v2", module: :scim, defaults: { format: :json } do
    get "ServiceProviderConfig", to: "metadata#service_provider_config"
    get "ResourceTypes", to: "metadata#resource_types"
    get "ResourceTypes/:id", to: "metadata#resource_type"
    get "Schemas", to: "metadata#schemas"
    get "Schemas/:id", to: "metadata#schema", constraints: { id: /[^\/]+/ }

    post "Bulk", to: "bulk#create"

    get "Users", to: "users#index"
    post "Users", to: "users#create"
    get "Users/:id", to: "users#show"
    put "Users/:id", to: "users#replace"
    patch "Users/:id", to: "users#update"
    delete "Users/:id", to: "users#destroy"

    get "Groups", to: "groups#index"
    post "Groups", to: "groups#create"
    get "Groups/:id", to: "groups#show", constraints: { id: %r{[^/]+} }
    put "Groups/:id", to: "groups#replace", constraints: { id: %r{[^/]+} }
    patch "Groups/:id", to: "groups#update", constraints: { id: %r{[^/]+} }
    delete "Groups/:id", to: "groups#destroy", constraints: { id: %r{[^/]+} }
  end

  constraints(->(_request) { ::Rails.configuration.masks.manage }) do
    post "/manage/graphql", to: "manage/graphql#execute", as: :manage_graphql
    get "/manage/exports/:token", to: "manage/exports#show", as: :manage_export, constraints: { token: %r{[^/]+} }
    get "/manage/tenant-exports/:token", to: "manage/tenant_exports#show", as: :manage_tenant_export, constraints: { token: %r{[^/]+} }
    get "/manage(/*path)", to: "manage#index", as: :manage
  end

  get "/up", to: "health#show", as: :health
  get "/up/jobs", to: "health#jobs", as: :health_jobs
  get "/metrics", to: "metrics#show", as: :metrics

  root "account#index"
end
