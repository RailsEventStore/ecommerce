require "test_helper"

module ClientOrders
  class ProductRegisteredTest < InMemoryTestCase
    cover "ClientOrders*"

    def configure(event_store, _command_bus)
      ClientOrders::Configuration.new.call(event_store)
    end

    def test_reflects_change
      product_id = SecureRandom.uuid
      other_product_id = SecureRandom.uuid
      store_id = SecureRandom.uuid

      event_store.publish(ProductCatalog::ProductRegistered.new(data: { product_id: product_id }))
      event_store.publish(ProductCatalog::ProductRegistered.new(data: { product_id: other_product_id }))
      event_store.publish(Stores::ProductRegistered.new(data: { product_id: product_id, store_id: store_id }))
      event_store.publish(Stores::ProductRegistered.new(data: { product_id: other_product_id, store_id: SecureRandom.uuid }))

      assert_equal([product_id], ClientOrders.products_for_store(store_id).map(&:uid))
    end

    private

    def event_store
      Rails.configuration.event_store
    end

  end
end
