require "test_helper"

class PersistedStockMovementsTest < RealRESIntegrationTestCase
  def test_lists_stock_movements_since_the_last_delivery
    product_id = SecureRandom.uuid
    post "/admin/stores", params: { store_id: SecureRandom.uuid, name: "Test Store" }
    post "/available_vat_rates", params: { code: "10", rate: 10 }
    post "/products", params: { product_id: product_id, name: "Book", price: 10, vat_rate_code: "10" }
    post "/products/#{product_id}/supplies", params: { quantity: 10 }
    run_command(Inventory::Reserve.new(product_id, 4))
    post "/products/#{product_id}/supplies", params: { quantity: 5 }
    run_command(Inventory::Reserve.new(product_id, 2))

    assert_equal([["Delivered", 5], ["Reserved", 2]], StockMovements.since_last_delivery(product_id))
  end
end
