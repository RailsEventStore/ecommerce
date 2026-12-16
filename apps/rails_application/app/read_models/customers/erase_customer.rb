module Customers
  class EraseCustomer
    def call(event)
      Customer.find_by!(id: event.data.fetch(:customer_id)).update!(name: "Erased customer", login: nil)
    end
  end
end
