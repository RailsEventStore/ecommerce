module Customers
  class AssignStoreToOrder
    def call(event)
      Order.find_or_create_by!(order_uid: event.data.fetch(:order_id)).update!(store_id: event.data.fetch(:store_id))
    end
  end
end
