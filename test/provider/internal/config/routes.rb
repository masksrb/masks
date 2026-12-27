Rails.application.routes.draw do
  root "home#show"

  constraints(host: "auth.app.test") do
    mount Masks::Server::Engine, at: "/", as: :masks_server_on_subdomain
  end

  mount Masks::Server::Engine, at: "/auth"

  constraints(host: "partner.app.test") do
    mount Masks::Server::Engine, at: "/sso", as: :masks_server_for_partner
  end

  mask "/private", "/reports/*/edit", "/masked"
  mask "/api", policy: "api", scope: "read"
  mask "/staff", scope: "reports"
  mask "/auth"
  mask "/staff/billing", scope: "billing"
  mask "/private/api", policy: "api", scope: "read"
  mask "/vault", policy: "vault"
  mask "/either", policy: "either"
  mask "/nowhere", policy: "nowhere"

  get "/private/orders/:id", to: "stacked#open"
  get "/private/files/*name", to: "stacked#open"
  get "/staff/orders/:id", to: "stacked#open"
  get "/api/orders/:id", to: "stacked#open"
  %w[stacked stacked_child].each { |name| %w[first second open].each { |action| get "/#{name}/#{action}", to: "#{name}##{action}" } }

  get "/dashboard", to: "dashboard#show"
  get "/private", to: "dashboard#show"
  get "/private/deeper", to: "dashboard#show"
  get "/staff", to: "dashboard#show"
  get "/staff/billing", to: "dashboard#show"
  get "/private/api", to: "dashboard#api"
  get "/api", to: "dashboard#api"
  get "/either", to: "dashboard#api"
  get "/vault", to: "dashboard#show"
  get "/nowhere", to: "dashboard#show"
  post "/dashboard", to: "dashboard#show"
  get "/privateer", to: "dashboard#read_note"
  get "/reports/:id/edit", to: "dashboard#show"
  get "/api/things", to: "dashboard#api"
  get "/api/orders", to: "dashboard#orders"
  post "/note", to: "dashboard#note"
  get "/profile", to: "dashboard#profile"
  patch "/profile", to: "dashboard#profile"
  get "/note", to: "dashboard#read_note"
  get "/posts", to: "posts#index"
  get "/posts/:id", to: "posts#show"
  post "/posts", to: "posts#create"

  get "*path", to: "dashboard#show", constraints: ->(request) { request.format.html? }
end
