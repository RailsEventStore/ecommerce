module Client
  class InboxController < BaseController

    def index
      render html: ClientInbox::Rendering::InboxList.build(view_context, messages), layout: true
    end

    def mark_as_read
      message = messages.find(params.expect(:message_id))
      command_bus.call(Communication::ReadMessage.new(message.id))
      redirect_to client_inbox_path
    end

    private

    def messages
      ClientInbox.messages_for_client(current_client_id, current_store_id)
    end
  end
end
