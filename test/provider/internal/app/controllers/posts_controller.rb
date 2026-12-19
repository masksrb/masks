class PostsController < ApplicationController
  mask :create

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
