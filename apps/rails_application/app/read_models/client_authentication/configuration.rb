module ClientAuthentication
  class Account < ApplicationRecord
    self.table_name = "accounts"
  end

  class Client < ApplicationRecord
    self.table_name = "client_authentication_clients"

    def correct_password?(password)
      Account.find_by(client_id: id)&.password == Digest::SHA256.hexdigest(password)
    end
  end

  private_constant :Account, :Client

  def self.clients_for_store(store_id)
    return Client.none unless store_id

    Client.where(store_id: store_id)
  end

  class Configuration
    def call(event_store)
      clients = SingleTableReadModel.new(event_store, Client, :customer_id)
      clients.subscribe_copy(Crm::CustomerRegistered, :name)
      clients.subscribe_copy(Crm::CustomerRenamed, :name)
      clients.subscribe_copy(Stores::CustomerRegistered, :store_id)
      event_store.subscribe(CreateAccount.new, to: [Authentication::AccountConnectedToClient])
      event_store.subscribe(SetPassword.new, to: [Authentication::PasswordHashSet])
      event_store.subscribe(EraseClient.new, to: [Crm::CustomerErased])
    end
  end
end
