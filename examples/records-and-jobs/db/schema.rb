ActiveRecord::Schema.define do
  create_table :posts do |t|
    t.bigint :author_id, null: false, index: true
    t.string :title, null: false
  end
end
