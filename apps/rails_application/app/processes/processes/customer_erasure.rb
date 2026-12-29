module Processes
  class CustomerErasure
    def initialize(event_store)
      @event_store = event_store
    end

    def call(event)
      case event
      when Authentication::AccountConnectedToClient
        remember(event, event.data.fetch(:client_id))
      when Communication::MessageSent
        remember(event, event.data.fetch(:receiver_id))
      when Crm::CustomerErased
        erase(event.data.fetch(:customer_id))
      end
    end

    private

    def remember(event, customer_id)
      @event_store.link_event_to_stream(event, stream_name(customer_id))
    end

    def erase(customer_id)
      streams_of_customer(customer_id).each do |stream|
        @event_store.tombstone_stream(stream)
        @event_store.soft_delete_stream(stream)
      end
    end

    def streams_of_customer(customer_id)
      owning_streams(customer_id)
        .flat_map { |stream| @event_store.read.stream(stream).to_a }
        .flat_map { |event| @event_store.streams_of(event.event_id).map(&:name) }
        .uniq
        .reject { |stream| stream.start_with?("$") }
    end

    def owning_streams(customer_id)
      ["Crm::Customer$#{customer_id}"] + @event_store.read.stream(stream_name(customer_id)).map { |event| owning_stream(event) }
    end

    def owning_stream(event)
      case event
      when Authentication::AccountConnectedToClient
        "Authentication::Account$#{event.data.fetch(:account_id)}"
      when Communication::MessageSent
        "Communication::Message$#{event.data.fetch(:message_id)}"
      end
    end

    def stream_name(customer_id)
      "CustomerErasure$#{customer_id}"
    end
  end
end
