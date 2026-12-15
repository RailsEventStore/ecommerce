require "test_helper"

module ClientOrders
  class OrderDraftedTest < InMemoryTestCase
    cover "ClientOrders*"

    def configure(event_store, _command_bus)
      ClientOrders::Configuration.new.call(event_store)
    end

    def test_order_drafted
      order_id = SecureRandom.uuid

      event_store.publish(
        Pricing::OfferDrafted.new(
          data: {
            order_id: order_id
          }
        )
      )

      orders = Order.all
      assert_equal(1, orders.count)
      assert_equal(order_id, orders.first.order_uid)
      assert_equal("Draft", orders.first.state)
    end

    def test_orders_belong_to_the_registered_store_and_assigned_customer
      customer_id = SecureRandom.uuid
      other_customer_id = SecureRandom.uuid
      store_id = SecureRandom.uuid
      event_store.publish(Crm::CustomerRegistered.new(data: { customer_id: customer_id, name: "Owner" }))
      event_store.publish(Crm::CustomerRegistered.new(data: { customer_id: other_customer_id, name: "Other" }))
      order_id = draft_order(customer_id, store_id)
      draft_order(other_customer_id, store_id)
      draft_order(customer_id, SecureRandom.uuid)

      assert_equal([order_id], ClientOrders.orders_for_client(customer_id, store_id).map(&:order_uid))
    end

    private

    def draft_order(customer_id, store_id)
      order_id = SecureRandom.uuid
      event_store.publish(Pricing::OfferDrafted.new(data: { order_id: order_id }))
      event_store.publish(Stores::OfferRegistered.new(data: { order_id: order_id, store_id: store_id }))
      event_store.publish(Crm::CustomerAssignedToOrder.new(data: { order_id: order_id, customer_id: customer_id }))
      order_id
    end

    def event_store
      Rails.configuration.event_store
    end
  end
end
