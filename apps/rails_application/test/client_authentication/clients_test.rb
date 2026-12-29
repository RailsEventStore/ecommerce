require "test_helper"

module ClientAuthentication
  class ClientsTest < InMemoryTestCase
    cover "ClientAuthentication*"

    def configure(event_store, _command_bus)
      ClientAuthentication::Configuration.new.call(event_store)
    end

    def test_only_registered_clients_are_available_for_login_in_their_store
      store_id = SecureRandom.uuid
      other_store_id = SecureRandom.uuid
      client_id = register_client("First", store_id)
      other_id = register_client("Other", other_store_id)
      event_store.publish(Crm::CustomerRegistered.new(data: { customer_id: SecureRandom.uuid, name: "Unassigned" }))
      event_store.publish(Crm::CustomerRenamed.new(data: { customer_id: client_id, name: "Renamed" }))

      assert_equal([[client_id, "Renamed"]], ClientAuthentication.clients_for_store(store_id).pluck(:id, :name))
      assert_equal([[other_id, "Other"]], ClientAuthentication.clients_for_store(other_store_id).pluck(:id, :name))
      assert_empty(ClientAuthentication.clients_for_store(nil))
    end

    def test_password_must_match_the_selected_client_account
      store_id = SecureRandom.uuid
      client_id = register_client("First", store_id)
      other_id = register_client("Other", store_id)
      account_id = SecureRandom.uuid
      password = SecureRandom.hex(16)
      event_store.publish(Authentication::AccountConnectedToClient.new(data: { account_id: account_id, client_id: client_id }))
      event_store.publish(Authentication::PasswordHashSet.new(data: { account_id: account_id, password_hash: Digest::SHA256.hexdigest(password) }))

      clients = ClientAuthentication.clients_for_store(store_id)
      assert(clients.find(client_id).correct_password?(password))
      refute(clients.find(client_id).correct_password?(SecureRandom.hex(16)))
      refute(clients.find(other_id).correct_password?(password))
    end

    def test_erased_client_can_no_longer_log_in
      store_id = SecureRandom.uuid
      client_id = register_client("Jane Doe", store_id)
      other_id = register_client("Other", store_id)
      password = SecureRandom.hex(16)
      set_password(SecureRandom.uuid, client_id, password)
      set_password(SecureRandom.uuid, other_id, password)

      event_store.publish(Crm::CustomerErased.new(data: { customer_id: client_id }))

      assert_equal([other_id], ClientAuthentication.clients_for_store(store_id).ids)
      assert(ClientAuthentication.clients_for_store(store_id).find(other_id).correct_password?(password))
      refute(ClientAuthentication.clients_for_store(store_id).new(id: client_id).correct_password?(password))
    end

    private

    def set_password(account_id, client_id, password)
      event_store.publish(Authentication::AccountConnectedToClient.new(data: { account_id: account_id, client_id: client_id }))
      event_store.publish(Authentication::PasswordHashSet.new(data: { account_id: account_id, password_hash: Digest::SHA256.hexdigest(password) }))
    end

    def register_client(name, store_id)
      client_id = SecureRandom.uuid
      event_store.publish(Crm::CustomerRegistered.new(data: { customer_id: client_id, name: name }))
      event_store.publish(Stores::CustomerRegistered.new(data: { customer_id: client_id, store_id: store_id }))
      client_id
    end

    def event_store
      Rails.configuration.event_store
    end
  end
end
