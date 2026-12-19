Rails.application.routes.draw do
  mount Masks::Server::Engine, at: "/auth"

  root "home#show"
end
