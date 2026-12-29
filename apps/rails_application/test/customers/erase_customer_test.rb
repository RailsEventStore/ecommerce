require "test_helper"

module Customers
  class EraseCustomerTest < InMemoryTestCase
    cover "Customers::EraseCustomer*"

    def configure(event_store, _command_bus)
      Customers::Configuration.new.call(event_store)
    end

    def test_erases_name_and_login_only_of_matching_customer
      store_id = SecureRandom.uuid
      customer_id = SecureRandom.uuid
      other_customer_id = SecureRandom.uuid
      register_customer_with_login(customer_id, "Jane Doe", "jane", store_id)
      register_customer_with_login(other_customer_id, "John Doe", "john", store_id)

      event_store.publish(Crm::CustomerErased.new(data: { customer_id: customer_id }))

      assert_equal(["Erased customer", nil], Customers.customers_for_store(store_id).find(customer_id).slice(:name, :login).values)
      assert_equal(["John Doe", "john"], Customers.customers_for_store(store_id).find(other_customer_id).slice(:name, :login).values)
    end

    private

    def register_customer_with_login(customer_id, name, login, store_id)
      account_id = SecureRandom.uuid
      event_store.publish(Crm::CustomerRegistered.new(data: { customer_id: customer_id, name: name }))
      event_store.publish(Stores::CustomerRegistered.new(data: { customer_id: customer_id, store_id: store_id }))
      event_store.publish(Authentication::AccountConnectedToClient.new(data: { account_id: account_id, client_id: customer_id }))
      event_store.publish(Authentication::LoginSet.new(data: { account_id: account_id, login: login }))
    end

    def event_store
      Rails.configuration.event_store
    end
  end
end
