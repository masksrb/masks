Rails.application.routes.draw do
  mount Masks::Server::Engine, at: "/auth"

  get "/dashboard", to: "dashboard#show"
end
