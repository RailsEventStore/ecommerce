require_relative 'rendering/orders_list'
require_relative 'rendering/show_order'
require_relative 'rendering/edit_order'

require_relative 'product_handlers'
require_relative 'order_handlers'

module ClientOrders

  class Client < ApplicationRecord
    self.table_name = "clients"
  end

  class Order < ApplicationRecord
    self.table_name = "client_orders"

    def discounted_line_value(product_id)
      discounted_line_values.fetch(product_id, nil)&.to_d
    end

    def value_before_discounts
      total_value.to_d + free_product_saving
    end

    def savings
      value_before_discounts - discounted_value.to_d
    end

    def discounts_version
      updated_at&.utc&.iso8601(6)
    end

    def stream_name
      "client_orders_#{store_id}_#{client_uid}_#{order_uid}"
    end

    def broadcast_update(target_id, target, content, **attributes)
      return unless store_id && client_uid

      Turbo::StreamsChannel.broadcast_update_to(
        stream_name,
        target: "client_orders_#{target_id}_#{target}",
        attributes: attributes,
        html: content
      )
    end

    has_many :order_lines,
             -> { order(id: :asc) },
             class_name: "ClientOrders::OrderLine",
             foreign_key: :order_uid,
             primary_key: :order_uid
  end

  class OrderLine < ApplicationRecord
    self.table_name = "client_order_lines"

    def value
      product_price * product_quantity
    end
  end

  class Product < ApplicationRecord
    self.table_name = "client_order_products"
  end

  private_constant :Client, :Order, :OrderLine, :Product

  class TimePromotion < ApplicationRecord
    self.table_name = "client_orders_time_promotions"

    scope :current, -> { where("start_time < ? AND end_time > ?", Time.current, Time.current) }
  end

  def self.current_time_promotions_for_store(store_id)
    TimePromotion.where(store_id: store_id).current
  end

  def self.orders_for_client(client_id, store_id)
    Order.where(client_uid: client_id, store_id: store_id)
  end

  def self.products_for_store(store_id)
    Product.where(store_id: store_id)
  end

  def self.find_order(order_id)
    Order.find_by_order_uid(order_id)
  end

  class Configuration
    def call(event_store)
      event_store.subscribe(OrderHandlers::DraftOrder.new, to: [Pricing::OfferDrafted])
      event_store.subscribe(OrderHandlers::AssignStoreToOrder.new, to: [Stores::OfferRegistered])
      event_store.subscribe(OrderHandlers::ExpireOrder.new, to: [Pricing::OfferExpired])
      event_store.subscribe(OrderHandlers::CancelOrder.new, to: [Fulfillment::OrderCancelled])
      event_store.subscribe(OrderHandlers::SubmitOrder.new, to: [Fulfillment::OrderRegistered])
      event_store.subscribe(OrderHandlers::ConfirmOrder.new, to: [Fulfillment::OrderConfirmed])
      event_store.subscribe(AddItemToOrder.new, to: [Pricing::PriceItemAdded])
      event_store.subscribe(RemoveItemFromOrder.new, to: [Pricing::PriceItemRemoved])

      event_store.subscribe(CreateCustomer.new, to: [Crm::CustomerRegistered])
      event_store.subscribe(RenameCustomer.new, to: [Crm::CustomerRenamed])
      event_store.subscribe(EraseCustomer.new, to: [Crm::CustomerErased])
      event_store.subscribe(OrderHandlers::AssignCustomerToOrder.new, to: [Crm::CustomerAssignedToOrder])

      event_store.subscribe(ProductHandlers::ChangeProductName.new, to: [ProductCatalog::ProductNamed])
      event_store.subscribe(ProductHandlers::ChangeProductPrice.new, to: [Pricing::PriceSet])
      event_store.subscribe(ProductHandlers::RegisterProduct.new, to: [ProductCatalog::ProductRegistered])
      event_store.subscribe(ProductHandlers::AssignStoreToProduct.new, to: [Stores::ProductRegistered])
      event_store.subscribe(ProductHandlers::UpdateProductAvailability.new, to: [Inventory::AvailabilityChanged])
      event_store.subscribe(OrderHandlers::UpdateTimePromotionDiscount.new, to: [Pricing::PercentageDiscountSet])
      event_store.subscribe(OrderHandlers::RemoveTimePromotionDiscount.new, to: [Pricing::PercentageDiscountRemoved])
      event_store.subscribe(OrderHandlers::UpdateDiscount.new, to: [Pricing::PercentageDiscountSet, Pricing::PercentageDiscountChanged])
      event_store.subscribe(OrderHandlers::RemoveDiscount.new, to: [Pricing::PercentageDiscountRemoved])
      event_store.subscribe(
        OrderHandlers::UpdateOrderTotalValue.new,
        to: [Processes::TotalOrderValueUpdated]
      )

      event_store.subscribe(CreateTimePromotion.new, to: [Pricing::TimePromotionCreated])
      event_store.subscribe(AssignStoreToTimePromotion.new, to: [Stores::TimePromotionRegistered])
    end
  end
end
