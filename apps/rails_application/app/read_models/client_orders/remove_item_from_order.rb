module ClientOrders
  class RemoveItemFromOrder
    def call(event)
      order = Order.find_by!(order_uid: event.data.fetch(:order_id))
      broadcast_to_ui(order, persist_item(order, event.data.fetch(:product_id)))
      event_store.link_event_to_stream(event, "ClientOrders$all")
    end

    private

    def persist_item(order, product_id)
      item = order.order_lines.find_by!(product_id: product_id)
      item.product_quantity -= 1
      item.product_quantity > 0 ? item.save! : item.destroy!
      item
    end

    def broadcast_to_ui(order, item)
      order.broadcast_update(item.product_id, "product_quantity", item.product_quantity)
      order.broadcast_update(item.product_id, "value", ActiveSupport::NumberHelper.number_to_currency(item.value))
      order.broadcast_update(item.product_id, "remove_item_button", "") if item.product_quantity.zero?
      order.broadcast_update(order.order_uid, "submit_button", Rendering::SubmitButton.call(order.order_uid))
    end

    def event_store
      Rails.configuration.event_store
    end
  end
end
