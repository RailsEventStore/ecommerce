class ScopeClientOrdersToStores < ActiveRecord::Migration[8.0]
  def change
    add_column :client_orders, :store_id, :uuid
    add_column :client_order_products, :store_id, :uuid
    add_column :customers_orders, :store_id, :uuid
    add_index :client_orders, [:store_id, :client_uid]
    add_index :client_order_products, [:store_id, :uid]

    up_only do
      execute <<~SQL
        UPDATE client_orders SET store_id = orders.store_id
        FROM orders WHERE orders.uid = client_orders.order_uid
      SQL
      execute <<~SQL
        UPDATE client_order_products SET store_id = products.store_id
        FROM products WHERE products.id = client_order_products.uid
      SQL
      execute <<~SQL
        UPDATE customers_orders SET store_id = orders.store_id
        FROM orders WHERE orders.uid = customers_orders.order_uid
      SQL
      execute <<~SQL
        UPDATE customers SET paid_orders_summary = (
          SELECT COALESCE(SUM(discounted_value), 0) FROM client_orders
          WHERE client_uid = customers.id AND store_id = customers.store_id AND state = 'Paid'
        )
      SQL
    end

    remove_column :clients, :paid_orders_summary, :decimal, precision: 8, scale: 2, default: 0
  end
end
