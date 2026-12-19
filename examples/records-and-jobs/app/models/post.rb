class Post < ApplicationRecord
  belongs_to :author, class_name: "Masks::Server::Actor"

  validates :title, presence: true
end
