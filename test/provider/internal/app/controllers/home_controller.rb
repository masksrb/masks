class HomeController < ApplicationController
  def show
    @posts = Post.preload(:author).order(:id)
  end
end
