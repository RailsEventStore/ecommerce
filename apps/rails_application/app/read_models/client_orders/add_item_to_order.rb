module ClientOrders
  class AddItemToOrder
    include Rails.application.routes.url_helpers
    include ActionView::Helpers::UrlHelper
    include ActionView::Helpers::FormTagHelper

    def call(event)
      order = Order.find_by!(order_uid: event.data.fetch(:order_id))
      broadcast_to_ui(order, persist_item(order, event.data.fetch(:product_id)))
    end

    private

    def persist_item(order, product_id)
      item = order.order_lines.find_or_initialize_by(product_id: product_id) do |line|
        product = Product.find_by!(uid: product_id)
        line.product_name = product.name
        line.product_price = product.price
        line.product_quantity = 0
      end
      item.product_quantity += 1
      item.save!
      item
    end

    def broadcast_to_ui(order, item)
      order.broadcast_update(item.product_id, "product_quantity", item.product_quantity)
      order.broadcast_update(item.product_id, "value", ActiveSupport::NumberHelper.number_to_currency(item.value))
      order.broadcast_update(item.product_id, "remove_item_button", remove_button_html(order.order_uid, item.product_id))
      order.broadcast_update(order.order_uid, "submit_button", Rendering::SubmitButton.call(order.order_uid))
    end

    def remove_button_html(order_id, product_id)
      button_to("Remove", remove_item_client_order_path(id: order_id, product_id: product_id), class: "hover:underline text-blue-500")
    end
  end
end
