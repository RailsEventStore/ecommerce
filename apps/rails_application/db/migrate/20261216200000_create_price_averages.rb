class CreatePriceAverages < ActiveRecord::Migration[8.1]
  def change
    create_table :price_averages_last_10 do |t|
      t.uuid :product_id, null: false, index: { unique: true }
      t.decimal :average, precision: 12, scale: 4, null: false
    end

    create_table :price_averages_last_30_days do |t|
      t.uuid :product_id, null: false, index: { unique: true }
      t.decimal :average, precision: 12, scale: 4, null: false
    end
  end
end
