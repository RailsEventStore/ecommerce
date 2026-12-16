module StockMovements
  class StockMovementList < ApplicationRecord
    self.table_name = "stock_movements"
  end

  private_constant :StockMovementList

  def self.since_last_delivery(product_id)
    StockMovementList.where(product_id: product_id).pick(:movements) || []
  end

  class Configuration
    def call(event_store)
      event_store.subscribe(
        ListMovementsSinceLastDelivery.new(event_store),
        to: [Inventory::StockLevelChanged, Inventory::StockReserved, Inventory::StockReleased]
      )
    end
  end

  class ListMovementsSinceLastDelivery
    def initialize(event_store)
      @event_store = event_store
    end

    def call(event)
      product_id = event.data.fetch(:product_id)
      @event_store.link_event_to_stream(event, stream_name(product_id), expected_version: :auto)
      start_from(event, product_id) if delivery?(event)
      StockMovementList.upsert({ product_id: product_id, movements: movements(product_id) }, unique_by: :product_id)
    end

    private

    def start_from(event, product_id)
      @event_store.truncate_stream(stream_name(product_id), before: @event_store.position_in_stream(event.event_id, stream_name(product_id)))
    end

    def movements(product_id)
      @event_store.read.stream(stream_name(product_id)).map { |movement| [kind(movement), movement.data.fetch(:quantity).abs] }
    end

    def delivery?(event)
      event.instance_of?(Inventory::StockLevelChanged) && event.data.fetch(:quantity).positive?
    end

    def kind(movement)
      case movement
      when Inventory::StockReserved
        "Reserved"
      when Inventory::StockReleased
        "Released"
      else
        delivery?(movement) ? "Delivered" : "Dispatched"
      end
    end

    def stream_name(product_id)
      "StockMovements$#{product_id}"
    end
  end
end
