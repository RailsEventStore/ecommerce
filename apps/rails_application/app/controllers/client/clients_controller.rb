module Client
  class ClientsController < BaseController

    skip_before_action :ensure_logged_in, only: [:index, :login, :logout]

    def index
      if current_client_id
        redirect_to client_orders_path
      else
        render html: Login.build(view_context, store_clients), layout: true
      end
    end

    def login
      client = store_clients.find(params.expect(:client_id))
      if params[:password].present? && !client.correct_password?(params[:password])
        return redirect_to clients_path, alert: "Incorrect password"
      end

      reset_session
      session[:client_id] = client.id
      redirect_to client_orders_path
    end

    def logout
      reset_session
      redirect_to clients_path
    end
  end
end
