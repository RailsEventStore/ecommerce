module Processes
  class CloseFinishedOrder
    def initialize(event_store)
      @event_store = event_store
    end

    def call(event)
      @event_store.tombstone_stream("Fulfillment::Order$#{event.data.fetch(:order_id)}")
    end
  end
end
