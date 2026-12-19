class Post < ApplicationRecord
  belongs_to :author, class_name: "Masks::Server::Actor"
end
