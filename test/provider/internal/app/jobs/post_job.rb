class PostJob < ApplicationJob
  class << self
    attr_accessor :performed
  end

  def perform(post, actor)
    self.class.performed = { title: post.title, author: post.author&.nickname, actor: actor.nickname,
                             groups: actor.group_labels, tenant: Masks::Server::Current.tenant&.subdomain }
  end
end
