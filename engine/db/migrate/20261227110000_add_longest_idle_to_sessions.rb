class AddLongestIdleToSessions < ActiveRecord::Migration[8.1]
  def change
    add_column :sessions, :longest_idle, :integer, null: false, default: 0
  end
end
