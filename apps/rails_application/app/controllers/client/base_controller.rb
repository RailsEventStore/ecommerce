module Client
  class BaseController < ApplicationController

    layout "client_panel"
    before_action :no_store
    before_action :clear_invalid_client
    before_action :ensure_logged_in

    helper_method :current_client_id

    private

    def current_client_id
      session[:client_id]
    end

    def store_clients
      ClientAuthentication.clients_for_store(current_store_id)
    end

    def clear_invalid_client
      session.delete(:client_id) if current_client_id && !store_clients.exists?(id: current_client_id)
    end

    def ensure_logged_in
      redirect_to clients_path unless current_client_id
    end
  end
end
