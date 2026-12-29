module ClientInbox
  class Recipient < ApplicationRecord
    self.table_name = "client_inbox_recipients"
  end

  class Message < ApplicationRecord
    self.table_name = "client_inbox_messages"
  end

  private_constant :Recipient, :Message

  def self.messages_for_client(client_id, store_id)
    Message.where(client_uid: Recipient.where(id: client_id, store_id: store_id))
  end

  class Configuration
    def call(event_store)
      event_store.subscribe(RegisterRecipient.new, to: [Stores::CustomerRegistered])
      event_store.subscribe(CreateMessage.new, to: [Communication::MessageSent])
      event_store.subscribe(ReadMessage.new, to: [Communication::MessageRead])
      event_store.subscribe(DeleteMessages.new, to: [Crm::CustomerErased])
    end
  end

  class RegisterRecipient
    def call(event)
      Recipient.create!(id: event.data.fetch(:customer_id), store_id: event.data.fetch(:store_id))
    end
  end

  class CreateMessage
    def call(event)
      Message.create!(
        id: event.data.fetch(:message_id),
        client_uid: event.data.fetch(:receiver_id),
        title: event.data.fetch(:message)
      )
    end
  end

  class DeleteMessages
    def call(event)
      Message.where(client_uid: event.data.fetch(:customer_id)).delete_all
    end
  end

  class ReadMessage
    def call(event)
      Message.find(event.data.fetch(:message_id)).update!(read: true)
    end
  end
end
