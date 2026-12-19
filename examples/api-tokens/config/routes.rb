Rails.application.routes.draw do
  mount Masks::Server::Engine, at: "/auth"

  mask "/api", with: :token, scope: "orders"

  namespace :api do
    resources :orders, only: %i[index destroy]
  end
end
