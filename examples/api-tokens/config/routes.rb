Rails.application.routes.draw do
  mount Masks::Server::Engine, at: "/auth"

  mask "/api", policy: "api", scope: "orders"

  namespace :api do
    resources :orders, only: %i[index destroy]
  end
end
