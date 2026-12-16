require "test_helper"

module Processes
  class CloseFinishedOrderTest < InMemoryTestCase
    cover "Processes::CloseFinishedOrder*"

    def configure(event_store, command_bus)
      Fulfillment::Configuration.new(-> { Fulfillment::FakeNumberGenerator.new }).call(event_store, command_bus)
      event_store.subscribe(CloseFinishedOrder.new(event_store), to: [Fulfillment::OrderConfirmed, Fulfillment::OrderCancelled])
    end

    def test_new_order_stays_open
      run_command(Fulfillment::RegisterOrder.new(order_id))

      refute(event_store.stream_metadata(stream_name(order_id)).tombstoned?)
    end

    def test_confirmed_order_is_closed_for_good
      run_command(Fulfillment::RegisterOrder.new(order_id))
      run_command(Fulfillment::RegisterOrder.new(other_order_id))
      run_command(Fulfillment::ConfirmOrder.new(order_id))

      assert(event_store.stream_metadata(stream_name(order_id)).tombstoned?)
      refute(event_store.stream_metadata(stream_name(other_order_id)).tombstoned?)
      assert_raises(RubyEventStore::StreamTombstoned) { append_to(order_id) }
      assert_equal([Fulfillment::OrderRegistered, Fulfillment::OrderConfirmed], event_store.read.stream(stream_name(order_id)).map(&:class))
    end

    def test_cancelled_order_is_closed_for_good
      run_command(Fulfillment::RegisterOrder.new(order_id))
      run_command(Fulfillment::CancelOrder.new(order_id))

      assert(event_store.stream_metadata(stream_name(order_id)).tombstoned?)
      assert_raises(RubyEventStore::StreamTombstoned) { append_to(order_id) }
      assert_raises(Fulfillment::Order::InvalidState) { run_command(Fulfillment::ConfirmOrder.new(order_id)) }
    end

    private

    def event_store
      Rails.configuration.event_store
    end

    def stream_name(id)
      "Fulfillment::Order$#{id}"
    end

    def append_to(id)
      event_store.append(Fulfillment::OrderConfirmed.new(data: { order_id: id }), stream_name: stream_name(id))
    end

    def order_id
      @order_id ||= SecureRandom.uuid
    end

    def other_order_id
      @other_order_id ||= SecureRandom.uuid
    end
  end
end
