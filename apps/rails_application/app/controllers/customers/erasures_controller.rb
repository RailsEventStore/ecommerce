module Customers
  class ErasuresController < ApplicationController
    def create
      command_bus.(Crm::EraseCustomer.new(Customers.find_customer_in_store(params[:customer_id], current_store_id).id))
      redirect_to customers_path, notice: "Customer was erased"
    end
  end
end
