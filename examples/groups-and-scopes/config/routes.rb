Rails.application.routes.draw do
  mount Masks::Server::Engine, at: "/auth"

  get "/staff", to: "staff#show"
  get "/reports", to: "reports#index"
end
