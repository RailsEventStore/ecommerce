require "test_helper"

module PriceAverageLast30Days
  class PriceAverageLast30DaysTest < InMemoryTestCase
    cover "PriceAverageLast30Days*"

    def configure(event_store, _command_bus)
      PriceAverageLast30Days::Configuration.new.call(event_store)
    end

    def test_no_average_without_prices
      assert_nil(PriceAverageLast30Days.average_price(product_id))
    end

    def test_averages_prices_of_a_product
      set_price(product_id, 10)
      set_price(product_id, 20)
      set_price(other_product_id, 100)
      set_price(product_id, 60)

      assert_equal(30, PriceAverageLast30Days.average_price(product_id))
      assert_equal(100, PriceAverageLast30Days.average_price(other_product_id))
    end

    def test_keeps_prices_of_the_last_30_days
      set_price(product_id, 10)
      set_price(product_id, 20)

      assert_equal(30 * 24 * 3600, event_store.stream_metadata(stream_name).max_age)
      assert_nil(event_store.stream_metadata(stream_name).max_count)
      assert_equal(1, event_store.read.stream("$$#{stream_name}").count)
    end

    def test_reset_hides_every_price
      set_price(product_id, 1000)
      set_price(other_product_id, 100)

      PriceAverageLast30Days.reset(event_store, product_id)

      assert_nil(PriceAverageLast30Days.average_price(product_id))
      assert_equal(100, PriceAverageLast30Days.average_price(other_product_id))
      assert_equal([], event_store.read.stream(stream_name).to_a)
    end

    def test_prices_after_reset_start_a_new_average
      set_price(product_id, 1000)
      PriceAverageLast30Days.reset(event_store, product_id)

      set_price(product_id, 10)
      set_price(product_id, 20)

      assert_equal(BigDecimal("15"), PriceAverageLast30Days.average_price(product_id))
    end

    def test_undo_reset_brings_back_every_price
      set_price(product_id, 10)
      set_price(product_id, 20)
      PriceAverageLast30Days.reset(event_store, product_id)
      set_price(product_id, 60)

      missing = PriceAverageLast30Days.undo_reset(event_store, product_id)

      assert_equal(0, missing)
      assert_equal(30, PriceAverageLast30Days.average_price(product_id))
    end

    private

    def event_store
      Rails.configuration.event_store
    end

    def stream_name
      "PriceAverageLast30Days$#{product_id}"
    end

    def product_id
      @product_id ||= SecureRandom.uuid
    end

    def other_product_id
      @other_product_id ||= SecureRandom.uuid
    end

    def set_price(id, price)
      event_store.publish(Pricing::PriceSet.new(data: { product_id: id, price: BigDecimal(price.to_s) }))
    end
  end
end
