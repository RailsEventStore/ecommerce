require "test_helper"

class PersistedScavengerTest < RealRESIntegrationTestCase
  def setup
    @product_id = SecureRandom.uuid
    post "/admin/stores", params: { store_id: SecureRandom.uuid, name: "Test Store" }
    post "/available_vat_rates", params: { code: "10", rate: 10 }
    post "/products", params: { product_id: @product_id, name: "Book", price: 1, vat_rate_code: "10" }
  end

  def test_keeps_the_last_10_prices_in_the_average
    (2..12).each { |price| set_price(price) }

    scavenge
    set_price(13)

    assert_equal(BigDecimal("8"), PriceAverageLast10.average_price(@product_id))
    assert_equal((3..13).to_a, prices_in("PriceAverageLast10$#{@product_id}"))
  end

  def test_keeps_prices_of_the_last_30_days_in_the_average
    travel_to(31.days.ago) { set_price(1000) }
    set_price(10)

    scavenge
    set_price(20)

    assert_equal(BigDecimal("15"), PriceAverageLast30Days.average_price(@product_id))
    assert_equal([10, 20], prices_in("PriceAverageLast30Days$#{@product_id}"))
  end

  def test_removes_stock_movements_before_the_last_delivery
    post "/products/#{@product_id}/supplies", params: { quantity: 10 }
    run_command(Inventory::Reserve.new(@product_id, 4))
    post "/products/#{@product_id}/supplies", params: { quantity: 5 }

    scavenge

    assert_equal(2, event_store.restore_stream("StockMovements$#{@product_id}").missing)
    assert_equal([["Delivered", 5]], StockMovements.since_last_delivery(@product_id))
  end

  private

  def event_store
    Rails.configuration.event_store
  end

  def set_price(price)
    patch "/products/#{@product_id}", params: { product_id: @product_id, price: price }
  end

  def prices_in(stream)
    event_store.read.stream(stream).map { |event| event.data.fetch(:price) }
  end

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
