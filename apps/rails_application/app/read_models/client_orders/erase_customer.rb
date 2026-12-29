module ClientOrders
  class EraseCustomer
    def call(event)
      Client.find_by!(uid: event.data.fetch(:customer_id)).update!(name: "Erased customer")
    end
  end
end
