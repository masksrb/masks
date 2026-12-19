class PostMailer < ApplicationMailer
  def published(post)
    @post = post

    mail to: post.author.email, subject: "Your post is published"
  end
end
