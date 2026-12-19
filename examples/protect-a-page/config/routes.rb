Rails.application.routes.draw do
  mount Masks::Server::Engine, at: "/auth"

  mask "/reports", scope: "reports"

  root "home#show"
  get "/dashboard", to: "dashboard#show"
  get "/reports", to: "reports#index"
end
