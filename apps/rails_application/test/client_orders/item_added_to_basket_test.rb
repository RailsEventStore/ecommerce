require "test_helper"

module ClientOrders
  class ItemAddedToBasketTest < InMemoryTestCase
    include ActionCable::TestHelper
    cover "ClientOrders*"

    def configure(event_store, _command_bus)
      ClientOrders::Configuration.new.call(event_store)
    end

    def test_item_updates_follow_the_current_customer_of_the_order
      order_id = SecureRandom.uuid
      store_id = SecureRandom.uuid
      product_id = SecureRandom.uuid
      customer_id = SecureRandom.uuid
      other_customer_id = SecureRandom.uuid
      event_store.publish(ProductCatalog::ProductRegistered.new(data: { product_id: product_id }))
      event_store.publish(Stores::ProductRegistered.new(data: { product_id: product_id, store_id: store_id }))
      event_store.publish(Pricing::PriceSet.new(data: { product_id: product_id, price: 20 }))
      draft_order(order_id)
      event_store.publish(Stores::OfferRegistered.new(data: { order_id: order_id, store_id: store_id }))
      [customer_id, other_customer_id].each do |id|
        event_store.publish(Crm::CustomerRegistered.new(data: { customer_id: id, name: "Customer" }))
        event_store.publish(Crm::CustomerAssignedToOrder.new(data: { order_id: order_id, customer_id: id }))
      end

      assert_no_broadcasts("client_orders_#{store_id}_#{customer_id}_#{order_id}") do
        event_store.publish(Pricing::PriceItemAdded.new(data: { order_id: order_id, product_id: product_id, price: 20 }))
        event_store.publish(Pricing::PriceItemRemoved.new(data: { order_id: order_id, product_id: product_id, price: 20 }))
      end
      [1, 0].each do |quantity|
        assert_broadcast_on("client_orders_#{store_id}_#{other_customer_id}_#{order_id}",
          %(<turbo-stream action="update" target="client_orders_#{product_id}_product_quantity"><template>#{quantity}</template></turbo-stream>))
      end
    end

    def test_add_new_item
      product_id = SecureRandom.uuid
      event_store.publish(ProductCatalog::ProductRegistered.new(data: { product_id: product_id }))
      event_store.publish(ProductCatalog::ProductNamed.new(data: { product_id: product_id, name: "test" }))
      event_store.publish(Pricing::PriceSet.new(data: { product_id: product_id, price: 49 }))

      order_id = SecureRandom.uuid
      draft_order(order_id)

      event_store.publish(
        Pricing::PriceItemAdded.new(
          data: {
            order_id: order_id,
            product_id: product_id,
            price: 49,
            base_total_value: 49,
            total_value: 49,
          }
        )
      )

      assert_equal(OrderLine.count, 1)
      order_line = OrderLine.find_by(order_uid: order_id)
      assert_equal(order_line.product_id, product_id)
      assert_equal(order_line.product_name, "test")
      assert_equal(order_line.product_quantity, 1)
      assert_equal(order_line.product_price, 49)
      assert_equal(order_line.value, 49)

      assert_equal(Order.count, 1)
      order = Order.find_by(order_uid: order_id)
      assert_equal(order.state, "Draft")
      assert_nil(order.client_uid)
      assert_nil(order.number)
    end

    def test_add_the_same_item_2nd_time
      product_id = SecureRandom.uuid
      event_store.publish(ProductCatalog::ProductRegistered.new(data: { product_id: product_id }))
      event_store.publish(ProductCatalog::ProductNamed.new(data: { product_id: product_id, name: "test" }))
      event_store.publish(Pricing::PriceSet.new(data: { product_id: product_id, price: 49 }))

      order_id = SecureRandom.uuid
      draft_order(order_id)
      event_store.publish(
        Pricing::PriceItemAdded.new(
          data: {
            order_id: order_id,
            product_id: product_id,
            price: 49,
            base_total_value: 49,
            total_value: 49,
          }
        )
      )

      event_store.publish(
        Pricing::PriceItemAdded.new(
          data: {
            order_id: order_id,
            product_id: product_id,
            price: 49,
            base_total_value: 98,
            total_value: 98,
          }
        )
      )

      assert_equal(OrderLine.count, 1)
      order_line = OrderLine.find_by(order_uid: order_id)
      assert_equal(order_line.product_id, product_id)
      assert_equal(order_line.product_name, "test")
      assert_equal(order_line.product_quantity, 2)
      assert_equal(order_line.product_price, 49)
      assert_equal(order_line.value, 98)

      assert_equal(Order.count, 1)
      order = Order.find_by(order_uid: order_id)
      assert_equal(order.state, "Draft")
      assert_nil(order.client_uid)
      assert_nil(order.number)
    end

    def test_add_another_item
      product_id = SecureRandom.uuid
      event_store.publish(ProductCatalog::ProductRegistered.new(data: { product_id: product_id }))
      event_store.publish(ProductCatalog::ProductNamed.new(data: { product_id: product_id, name: "test" }))
      event_store.publish(Pricing::PriceSet.new(data: { product_id: product_id, price: 20 }))

      another_product_id = SecureRandom.uuid
      event_store.publish(ProductCatalog::ProductRegistered.new(data: { product_id: another_product_id }))
      event_store.publish(ProductCatalog::ProductNamed.new(data: { product_id: another_product_id, name: "2nd one" }))
      event_store.publish(Pricing::PriceSet.new(data: { product_id: another_product_id, price: 20 }))

      order_id = SecureRandom.uuid
      draft_order(order_id)
      event_store.publish(
        Pricing::PriceItemAdded.new(
          data: {
            order_id: order_id,
            product_id: product_id,
            price: 20,
            base_total_value: 20,
            total_value: 20,
          }
        )
      )

      event_store.publish(
        Pricing::PriceItemAdded.new(
          data: {
            order_id: order_id,
            product_id: another_product_id,
            price: 20,
            base_total_value: 40,
            total_value: 40,
          }
        )
      )

      order = ClientOrders.find_order(order_id)
      assert_equal(order.order_lines.count, 2)
      order_lines = order.order_lines
      assert_equal(
        [product_id, another_product_id],
        order_lines.map(&:product_id)
      )
      assert_equal(order_lines[0].product_id, product_id)
      assert_equal(order_lines[0].product_name, "test")
      assert_equal(order_lines[0].product_quantity, 1)

      assert_equal(order_lines[1].product_id, another_product_id)
      assert_equal(order_lines[1].product_name, "2nd one")
      assert_equal(order_lines[1].product_quantity, 1)

      assert_equal(Order.count, 1)
      order = Order.find_by(order_uid: order_id)
      assert_equal(order.state, "Draft")
      assert_nil(order.client_uid)
      assert_nil(order.number)

      draft_order(another_order_id)
      [order_id, another_order_id].each do |id|
        event_store.publish(Pricing::PriceItemAdded.new(data: { order_id: id, product_id: product_id, price: 20 }))
      end

      assert_equal(3, ClientOrders.find_order(order_id).order_lines.sum(:product_quantity))
      assert_equal(1, ClientOrders.find_order(another_order_id).order_lines.sum(:product_quantity))

      [product_id, product_id, another_product_id].each do |id|
        event_store.publish(Pricing::PriceItemRemoved.new(data: { order_id: order_id, product_id: id, price: 20 }))
      end
      event_store.define_singleton_method(:read) { raise "Item counts must use projected state" }

      assert_equal(0, ClientOrders.find_order(order_id).order_lines.sum(:product_quantity))
      assert_equal(1, ClientOrders.find_order(another_order_id).order_lines.sum(:product_quantity))
    end

    private

    def another_order_id
      @another_order_id ||= SecureRandom.uuid
    end

    def draft_order(order_id)
      event_store.publish(Pricing::OfferDrafted.new(data: { order_id: order_id }))
    end

    def event_store
      Rails.configuration.event_store
    end
  end
end
