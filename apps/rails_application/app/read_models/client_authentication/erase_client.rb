module ClientAuthentication
  class EraseClient
    def call(event)
      Client.where(id: event.data.fetch(:customer_id)).delete_all
      Account.where(client_id: event.data.fetch(:customer_id)).delete_all
    end
  end
end
