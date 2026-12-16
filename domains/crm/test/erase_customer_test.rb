require_relative "test_helper"

module Crm
  class EraseCustomerTest < Test
    cover "Crm*"

    def test_registered_customer_can_be_erased
      customer_id = SecureRandom.uuid
      register_customer(customer_id, fake_name)

      assert_events("Crm::Customer$#{customer_id}", CustomerErased.new(data: { customer_id: customer_id })) do
        erase_customer(customer_id)
      end
    end

    def test_unknown_customer_cannot_be_erased
      assert_raises(Customer::NotExists) do
        erase_customer(SecureRandom.uuid)
      end
    end

    def test_customer_cannot_be_erased_twice
      customer_id = SecureRandom.uuid
      register_customer(customer_id, fake_name)
      erase_customer(customer_id)

      assert_raises(Customer::AlreadyErased) do
        erase_customer(customer_id)
      end
    end

    private

    def erase_customer(customer_id)
      run_command(EraseCustomer.new(customer_id))
    end
  end
end
