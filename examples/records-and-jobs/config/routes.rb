Rails.application.routes.draw do
  mount Masks::Server::Engine, at: "/auth"

  resources :posts, only: %i[index show new create]
end
