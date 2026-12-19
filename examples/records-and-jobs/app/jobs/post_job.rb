class PostJob < ApplicationJob
  def perform(post)
    PostMailer.published(post).deliver_now if post.author.email.present?
  end
end
