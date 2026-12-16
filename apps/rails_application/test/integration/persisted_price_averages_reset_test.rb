require "test_helper"

class PersistedPriceAveragesResetTest < RealRESIntegrationTestCase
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

    assert_select "#notice", text: "Price averages were restored without 2 prices already removed for good"
    assert_equal(1000, PriceAverageLast10.average_price(product_id))
    assert_equal(1000, PriceAverageLast30Days.average_price(product_id))
  end

  private

  def scavenge
    RubyEventStore::Scavenger::Runner.active_record(
      serializer: JSON,
      allow_in_process: true,
      grace_period: 0,
      force: true,
      policy: :purge,
      confirm: :i_understand_global_position_gaps
    ).call(dry_run: false)
  end
end
