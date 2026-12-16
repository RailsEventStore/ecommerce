require "test_helper"

module PriceAverageLast10
  class PriceAverageLast10Test < InMemoryTestCase
    cover "PriceAverageLast10*"

    def configure(event_store, _command_bus)
      PriceAverageLast10::Configuration.new.call(event_store)
    end

    def test_no_average_without_prices
      assert_nil(PriceAverageLast10.average_price(product_id))
    end

    def test_averages_prices_of_a_product
      set_price(product_id, 10)
      set_price(product_id, 20)
      set_price(other_product_id, 100)
      set_price(product_id, 60)

      assert_equal(30, PriceAverageLast10.average_price(product_id))
      assert_equal(100, PriceAverageLast10.average_price(other_product_id))
    end

    def test_averages_every_price_the_stream_still_holds
      12.times { |index| set_price(product_id, index + 1) }

      assert_equal(BigDecimal("6.5"), PriceAverageLast10.average_price(product_id))
    end

    def test_keeps_the_last_10_prices
      set_price(product_id, 10)
      set_price(product_id, 20)

      assert_equal(10, event_store.stream_metadata(stream_name).max_count)
      assert_nil(event_store.stream_metadata(stream_name).max_age)
      assert_equal(1, event_store.read.stream("$$#{stream_name}").count)
    end

    def test_reset_hides_every_price
      set_price(product_id, 1000)
      set_price(other_product_id, 100)

      PriceAverageLast10.reset(event_store, product_id)

      assert_nil(PriceAverageLast10.average_price(product_id))
      assert_equal(100, PriceAverageLast10.average_price(other_product_id))
      assert_equal([], event_store.read.stream(stream_name).to_a)
    end

    def test_prices_after_reset_start_a_new_average
      set_price(product_id, 1000)
      PriceAverageLast10.reset(event_store, product_id)

      set_price(product_id, 10)
      set_price(product_id, 20)

      assert_equal(BigDecimal("15"), PriceAverageLast10.average_price(product_id))
    end

    def test_undo_reset_brings_back_every_price
      set_price(product_id, 10)
      set_price(product_id, 20)
      PriceAverageLast10.reset(event_store, product_id)
      set_price(product_id, 60)

      missing = PriceAverageLast10.undo_reset(event_store, product_id)

      assert_equal(0, missing)
      assert_equal(30, PriceAverageLast10.average_price(product_id))
    end

    private

    def event_store
      Rails.configuration.event_store
    end

    def stream_name
      "PriceAverageLast10$#{product_id}"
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
