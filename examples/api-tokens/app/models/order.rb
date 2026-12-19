class Order < ApplicationRecord
  belongs_to :customer, class_name: "Masks::Server::Actor"
end
