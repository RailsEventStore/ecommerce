class ProjectClientStoreMembership < ActiveRecord::Migration[8.0]
  def change
    create_table :client_authentication_clients, id: :uuid do |t|
      t.string :name
      t.uuid :store_id, index: true
    end

    create_table :client_inbox_recipients, id: :uuid do |t|
      t.uuid :store_id, null: false
    end

    up_only do
      execute <<~SQL
        INSERT INTO client_authentication_clients (id, name, store_id)
        SELECT id, name, store_id FROM customers
      SQL
      execute <<~SQL
        INSERT INTO client_inbox_recipients (id, store_id)
        SELECT id, store_id FROM customers WHERE store_id IS NOT NULL
      SQL
    end
  end
end
