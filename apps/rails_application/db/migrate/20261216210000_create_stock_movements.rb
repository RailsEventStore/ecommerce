class CreateStockMovements < ActiveRecord::Migration[8.1]
  def change
    create_table :stock_movements do |t|
      t.uuid :product_id, null: false
      t.jsonb :movements, null: false
    end
    add_index :stock_movements, :product_id, unique: true
  end
end
