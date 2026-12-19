ActiveRecord::Schema.define do
  create_table :orders do |t|
    t.bigint :customer_id, null: false, index: true
    t.string :item, null: false
  end
end
