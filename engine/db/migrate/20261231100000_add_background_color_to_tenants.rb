class AddBackgroundColorToTenants < ActiveRecord::Migration[8.1]
  def change
    add_column :tenants, :background_color, :string
  end
end
