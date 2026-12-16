require "test_helper"

class ScavengerTest < RealRESTestCase
  def setup
    run_command(ProductCatalog::RegisterProduct.new(product_id))
  end

  def test_keeps_the_last_10_prices_in_the_average
    (1..12).each { |price| set_price(price) }

    scavenge
    set_price(13)

    assert_equal(BigDecimal("8"), PriceAverageLast10.average_price(product_id))
    assert_equal((3..13).to_a, prices_in("PriceAverageLast10$#{product_id}"))
  end

  def test_keeps_prices_of_the_last_30_days_in_the_average
    travel_to(31.days.ago) { set_price(1000) }
    set_price(10)

    scavenge
    set_price(20)

    assert_equal(BigDecimal("15"), PriceAverageLast30Days.average_price(product_id))
    assert_equal([10, 20], prices_in("PriceAverageLast30Days$#{product_id}"))
  end

  def test_removes_stock_movements_before_the_last_delivery
    run_command(Inventory::Supply.new(product_id, 10))
    run_command(Inventory::Reserve.new(product_id, 4))
    run_command(Inventory::Supply.new(product_id, 5))
    run_command(Inventory::Reserve.new(product_id, 2))

    scavenge

    assert_equal(2, event_store.restore_stream("StockMovements$#{product_id}").missing)
    assert_equal([["Delivered", 5], ["Reserved", 2]], StockMovements.since_last_delivery(product_id))
  end

  private

  def product_id
    @product_id ||= SecureRandom.uuid
  end

  def set_price(price)
    run_command(Pricing::SetPrice.new(product_id, price))
  end

  def prices_in(stream)
    event_store.read.stream(stream).map { |event| event.data.fetch(:price) }
  end
end
