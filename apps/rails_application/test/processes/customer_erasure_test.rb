require "test_helper"

module Processes
  class CustomerErasureTest < InMemoryTestCase
    cover "Processes::CustomerErasure*"

    def configure(event_store, command_bus)
      Crm::Configuration.new.call(event_store, command_bus)
      Authentication::Configuration.new.call(event_store, command_bus)
      Communication::Configuration.new.call(event_store, command_bus)
      ClientAuthentication::Configuration.new.call(event_store)
      event_store.subscribe_to_all_events(RailsEventStore::LinkByEventType.new(event_store: event_store))
      event_store.subscribe(
        CustomerErasure.new(event_store),
        to: [Crm::CustomerErased, Authentication::AccountConnectedToClient, Communication::MessageSent]
      )
    end

    def test_hides_and_closes_every_stream_of_the_erased_customer
      register_customer_with_account_and_message(customer_id, account_id, message_id)

      run_command(Crm::EraseCustomer.new(customer_id))

      erased_streams.each do |stream|
        assert(event_store.stream_metadata(stream).tombstoned?, stream)
        assert(event_store.stream_metadata(stream).soft_deleted?, stream)
        assert_equal([], event_store.read.stream(stream).to_a, stream)
      end
    end

    def test_leaves_system_streams_to_the_event_store
      register_customer_with_account_and_message(customer_id, account_id, message_id)

      run_command(Crm::EraseCustomer.new(customer_id))

      assert_equal([customer_id], event_store.read.stream("$by_type_Crm::CustomerRegistered").map { |event| event.data.fetch(:customer_id) })
    end

    def test_keeps_streams_of_other_customers
      register_customer_with_account_and_message(customer_id, account_id, message_id)
      register_customer_with_account_and_message(other_customer_id, other_account_id, other_message_id)

      run_command(Crm::EraseCustomer.new(customer_id))

      other_streams.each do |stream|
        refute(event_store.stream_metadata(stream).deleted?, stream)
        refute_empty(event_store.read.stream(stream).to_a, stream)
      end
    end

    def test_erased_customer_cannot_change
      register_customer_with_account_and_message(customer_id, account_id, message_id)

      run_command(Crm::EraseCustomer.new(customer_id))

      assert_raises(RubyEventStore::StreamTombstoned) { run_command(Crm::RenameCustomer.new(customer_id, "Back again")) }
      assert_raises(RubyEventStore::StreamTombstoned) { run_command(Authentication::SetLogin.new(account_id, "back")) }
    end

    private

    def event_store
      Rails.configuration.event_store
    end

    def erased_streams
      [
        "Crm::Customer$#{customer_id}",
        "Authentication::Account$#{account_id}",
        "Communication::Message$#{message_id}",
        "CustomerErasure$#{customer_id}",
        "ClientAuthentication::Client$#{customer_id}$Crm::CustomerRegistered"
      ]
    end

    def other_streams
      [
        "Crm::Customer$#{other_customer_id}",
        "Authentication::Account$#{other_account_id}",
        "Communication::Message$#{other_message_id}",
        "CustomerErasure$#{other_customer_id}",
        "ClientAuthentication::Client$#{other_customer_id}$Crm::CustomerRegistered"
      ]
    end

    def register_customer_with_account_and_message(customer_id, account_id, message_id)
      run_command(Crm::RegisterCustomer.new(customer_id, "Jane Doe"))
      run_command(Authentication::RegisterAccount.new(account_id))
      run_command(Authentication::SetLogin.new(account_id, "jane"))
      run_command(Authentication::SetPasswordHash.new(account_id, "hash"))
      run_command(Authentication::ConnectAccountToClient.new(account_id, customer_id))
      run_command(Communication::SendMessage.new(message_id, customer_id, "Hello Jane"))
    end

    def customer_id
      @customer_id ||= SecureRandom.uuid
    end

    def account_id
      @account_id ||= SecureRandom.uuid
    end

    def message_id
      @message_id ||= SecureRandom.uuid
    end

    def other_customer_id
      @other_customer_id ||= SecureRandom.uuid
    end

    def other_account_id
      @other_account_id ||= SecureRandom.uuid
    end

    def other_message_id
      @other_message_id ||= SecureRandom.uuid
    end
  end
end
