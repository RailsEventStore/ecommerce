module Customers
  class AccountsController < ApplicationController
    before_action :load_customer

    def new
    end

    def create
      account_id = SecureRandom.uuid
      ActiveRecord::Base.transaction do
        command_bus.(Authentication::RegisterAccount.new(account_id))
        command_bus.(Authentication::ConnectAccountToClient.new(account_id, @customer_id))
        command_bus.(Authentication::SetLogin.new(account_id, params[:login]))
        command_bus.(Authentication::SetPasswordHash.new(account_id, Digest::SHA256.hexdigest(params[:password])))
      end
      redirect_to customers_path, notice: "Account was successfully created"
    end

    private

    def load_customer
      @customer_id = Customers.find_customer_in_store(params[:customer_id], current_store_id).id
    end
  end
end
