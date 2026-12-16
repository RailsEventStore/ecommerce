require "test_helper"

module StockMovements
  class StockMovementsTest < InMemoryTestCase
    cover "StockMovements*"

    def configure(event_store, _command_bus)
      StockMovements::Configuration.new.call(event_store)
    end

    def test_no_movements_without_stock_changes
      assert_equal([], StockMovements.since_last_delivery(product_id))
    end

    def test_lists_movements_of_a_product_in_order
      reserve(product_id, 2)
      release(product_id, 1)
      supply(other_product_id, 3)
      reserve(product_id, 1)

      assert_equal([["Reserved", 2], ["Released", 1], ["Reserved", 1]], StockMovements.since_last_delivery(product_id))
      assert_equal([["Delivered", 3]], StockMovements.since_last_delivery(other_product_id))
    end

    def test_lists_movements_since_the_last_delivery
      supply(product_id, 10)
      reserve(product_id, 2)
      dispatch(product_id, 2)
      supply(other_product_id, 7)
      supply(product_id, 5)
      reserve(product_id, 1)

      assert_equal([["Delivered", 5], ["Reserved", 1]], StockMovements.since_last_delivery(product_id))
      assert_equal([["Delivered", 7]], StockMovements.since_last_delivery(other_product_id))
    end

    def test_lists_dispatches_after_a_delivery
      supply(product_id, 10)
      dispatch(product_id, 2)
      reserve(product_id, 1)

      assert_equal([["Delivered", 10], ["Dispatched", 2], ["Reserved", 1]], StockMovements.since_last_delivery(product_id))
    end

    def test_hides_movements_before_the_last_delivery_from_the_stream
      supply(product_id, 10)
      dispatch(product_id, 2)
      supply(product_id, 5)

      assert_equal([5], event_store.read.stream(stream_name).map { |event| event.data.fetch(:quantity) })
      assert_equal(2, event_store.stream_metadata(stream_name).truncate_before)
    end

    private

    def event_store
      Rails.configuration.event_store
    end

    def stream_name
      "StockMovements$#{product_id}"
    end

    def product_id
      @product_id ||= SecureRandom.uuid
    end

    def other_product_id
      @other_product_id ||= SecureRandom.uuid
    end

    def supply(id, quantity)
      event_store.publish(Inventory::StockLevelChanged.new(data: { product_id: id, quantity: quantity, stock_level: quantity }))
    end

    def dispatch(id, quantity)
      event_store.publish(Inventory::StockLevelChanged.new(data: { product_id: id, quantity: -quantity, stock_level: 0 }))
    end

    def reserve(id, quantity)
      event_store.publish(Inventory::StockReserved.new(data: { product_id: id, quantity: quantity }))
    end

    def release(id, quantity)
      event_store.publish(Inventory::StockReleased.new(data: { product_id: id, quantity: quantity }))
    end
  end
end
