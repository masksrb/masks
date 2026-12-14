require "rails"
require "active_record/railtie"
require "active_job/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "masks/server"

module Host
  class Application < ::Rails::Application
    config.root = File.expand_path("..", __dir__)
    config.load_defaults 8.1
    config.eager_load = false
    config.consider_all_requests_local = true
    config.action_dispatch.show_exceptions = :none
    config.action_controller.allow_forgery_protection = false
    config.secret_key_base = "a-host-app-secret-key-base-that-masks-must-never-sign-with"
    config.logger = Logger.new(IO::NULL)
    config.active_support.deprecation = :silence
    config.hosts.clear
    config.active_job.queue_adapter = :test
    config.action_mailer.delivery_method = :test
    config.active_record.maintain_test_schema = false
    config.session_store :cookie_store, key: "_host_session"
    config.cache_store = :memory_store

    config.masks.mode = :engine
    config.masks.database = :masks
    config.masks.tenant = "app"
  end
end

Host::Application.initialize!

class DashboardController < ActionController::Base
  include Masks::Controller

  mask :show

  def show
    session[:host_seen] = true
    render plain: masks_actor.nickname
  end

  def note
    session[:host_note] = params[:note]
    head :ok
  end

  def read_note
    render plain: session[:host_note].to_s
  end

  def api
    render json: { actor: request.env["masks.actor"]&.nickname, scopes: masks_token&.scopes }
  end

  def orders
    return head(:forbidden) unless masks_scope?("orders")

    render json: { orders: [], token: masks_token.present?, actor: masks_actor&.nickname }
  end

  def profile
    masks_actor.update!(name: params[:name]) if params[:name]

    render json: { name: masks_actor&.name, groups: masks_actor&.group_labels, organizations: masks_actor&.organizations&.count,
                   tenant: Masks::Server::Current.tenant&.subdomain }
  end
end

class Post < ActiveRecord::Base
  belongs_to :author, class_name: "Masks::Server::Actor"
end

class PostsController < ActionController::Base
  include Masks::Controller

  def index
    render json: Post.preload(:author).order(:id).map { |post| { title: post.title, author: post.author&.nickname } }
  end

  def show
    post = Post.find(params[:id])

    render json: { title: post.title, author: post.author&.nickname, tenant: Masks::Server::Current.tenant&.subdomain,
                   current: Masks::Server::Current.actor&.nickname }
  end

  def create
    post = Post.create!(title: params[:title], author: masks_actor)
    PostJob.perform_later(post, masks_actor)

    render json: { id: post.id }
  end
end

class HostJob < ActiveJob::Base
  def perform
  end
end

class PostJob < ActiveJob::Base
  class << self
    attr_accessor :performed
  end

  def perform(post, actor)
    self.class.performed = { title: post.title, author: post.author&.nickname, actor: actor.nickname,
                             groups: actor.group_labels, tenant: Masks::Server::Current.tenant&.subdomain }
  end
end

Rails.application.routes.draw do
  constraints(host: "auth.app.test") do
    mount Masks::Server::Engine, at: "/", as: :masks_server_on_subdomain
  end

  mount Masks::Server::Engine, at: "/auth"

  constraints(host: "partner.app.test") do
    mount Masks::Server::Engine, at: "/sso", as: :masks_server_for_partner
  end

  mask "/private", "/reports/*/edit", "/masked"
  mask "/api", with: :token, scope: "read"
  mask "/staff", scope: "reports"
  mask "/auth"

  get "/dashboard", to: "dashboard#show"
  get "/private", to: "dashboard#show"
  get "/private/deeper", to: "dashboard#show"
  get "/staff", to: "dashboard#show"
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
