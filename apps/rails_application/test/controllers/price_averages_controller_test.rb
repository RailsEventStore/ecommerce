require "test_helper"

class PriceAveragesControllerTest < ActionDispatch::IntegrationTest
  def test_undo_reports_prices_the_scavenger_already_removed_and_keeps_the_newest
    product_id = SecureRandom.uuid
    post "/admin/stores", params: { store_id: SecureRandom.uuid, name: "Test Store" }
    post "/available_vat_rates", params: { code: "10", rate: 10 }
    post "/products", params: { product_id: product_id, name: "Book", price: 10, vat_rate_code: "10" }
    patch "/products/#{product_id}", params: { product_id: product_id, price: 1000 }

    post "/products/#{product_id}/reset_price_averages"
    scavenge
    post "/products/#{product_id}/undo_price_averages_reset"
    follow_redirect!

    assert_select("#notice", text: "Price averages were restored without 2 prices already removed for good")
    assert_select("dt + dd", text: "$1,000.00", count: 3)
  end
end
