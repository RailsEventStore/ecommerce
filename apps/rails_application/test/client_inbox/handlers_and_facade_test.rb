require "test_helper"

module ClientInbox
  class HandlersAndFacadeTest < InMemoryTestCase
    cover "ClientInbox*"

    def configure(event_store, _command_bus)
      ClientInbox::Configuration.new.call(event_store)
    end

    def test_welcome_message_is_visible_only_after_store_registration
      client_id = SecureRandom.uuid
      other_client_id = SecureRandom.uuid
      store_id = SecureRandom.uuid
      other_store_id = SecureRandom.uuid

      publish_message_sent(SecureRandom.uuid, client_id, "Welcome")
      assert_empty(ClientInbox.messages_for_client(client_id, store_id))
      register_recipient(client_id, store_id)
      register_recipient(other_client_id, other_store_id)
      publish_message_sent(SecureRandom.uuid, other_client_id, "Other")

      assert_equal(["Welcome"], ClientInbox.messages_for_client(client_id, store_id).pluck(:title))
      assert_equal(["Other"], ClientInbox.messages_for_client(other_client_id, other_store_id).pluck(:title))
      assert_empty(ClientInbox.messages_for_client(client_id, other_store_id))
      assert_empty(ClientInbox.messages_for_client(other_client_id, store_id))
    end

    def test_read_message_marks_only_matching_message_as_read
      client_id = SecureRandom.uuid
      store_id = SecureRandom.uuid
      register_recipient(client_id, store_id)
      first = SecureRandom.uuid
      second = SecureRandom.uuid
      publish_message_sent(first, client_id, "First")
      publish_message_sent(second, client_id, "Second")
      event_store.publish(Communication::MessageRead.new(data: { message_id: first }))

      messages = ClientInbox.messages_for_client(client_id, store_id)
      assert(messages.find(first).read?)
      refute(messages.find(second).read?)
    end

    def test_client_can_only_find_their_own_messages_in_their_store
      client_id = SecureRandom.uuid
      other_client_id = SecureRandom.uuid
      store_id = SecureRandom.uuid
      register_recipient(client_id, store_id)
      register_recipient(other_client_id, store_id)
      message_id = SecureRandom.uuid
      publish_message_sent(message_id, client_id, "Mine")
      publish_message_sent(SecureRandom.uuid, other_client_id, "Theirs")

      assert_equal([message_id], ClientInbox.messages_for_client(client_id, store_id).ids)
      assert_raises(ActiveRecord::RecordNotFound) { ClientInbox.messages_for_client(other_client_id, store_id).find(message_id) }
      assert_raises(ActiveRecord::RecordNotFound) { ClientInbox.messages_for_client(client_id, SecureRandom.uuid).find(message_id) }
    end

    def test_erased_client_messages_are_deleted
      client_id = SecureRandom.uuid
      other_client_id = SecureRandom.uuid
      store_id = SecureRandom.uuid
      register_recipient(client_id, store_id)
      register_recipient(other_client_id, store_id)
      publish_message_sent(SecureRandom.uuid, client_id, "Hello Jane")
      publish_message_sent(SecureRandom.uuid, other_client_id, "Hello John")

      event_store.publish(Crm::CustomerErased.new(data: { customer_id: client_id }))

      assert_empty(ClientInbox.messages_for_client(client_id, store_id))
      assert_equal(["Hello John"], ClientInbox.messages_for_client(other_client_id, store_id).pluck(:title))
    end

    private

    def register_recipient(client_id, store_id)
      event_store.publish(Stores::CustomerRegistered.new(data: { customer_id: client_id, store_id: store_id }))
    end

    def publish_message_sent(message_id, receiver_id, message)
      event_store.publish(
        Communication::MessageSent.new(
          data: { message_id: message_id, receiver_id: receiver_id, message: message }
        )
      )
    end

    def event_store
      Rails.configuration.event_store
    end
  end
end
