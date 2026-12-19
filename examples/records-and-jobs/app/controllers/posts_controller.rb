class PostsController < ApplicationController
  mask :new, :create

  def index
    @posts = Post.preload(:author).order(:id)
  end

  def show
    @post = Post.find(params[:id])
  end

  def new
    @post = Post.new
  end

  def create
    @post = Post.new(params.expect(post: [ :title ]).merge(author: masks_actor))

    if @post.save
      PostJob.perform_later(@post)
      redirect_to @post
    else
      render :new, status: :unprocessable_entity
    end
  end
end
