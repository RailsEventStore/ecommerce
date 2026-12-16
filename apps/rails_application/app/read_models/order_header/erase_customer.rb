module OrderHeader
  class EraseCustomer
    def call(event)
      Customer.find_by!(customer_id: event.data.fetch(:customer_id)).update!(name: "Erased customer")
      Header.where(customer_id: event.data.fetch(:customer_id)).update_all(customer: "Erased customer")
    end
  end
end
