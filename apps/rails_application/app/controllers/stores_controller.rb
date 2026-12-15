class StoresController < ApplicationController
  def switch
    store_id = params.expect(:store_id)
    session.delete(:client_id) unless store_id == current_store_id
    cookies[:current_store_id] = store_id
    redirect_back(fallback_location: root_path)
  end
end
