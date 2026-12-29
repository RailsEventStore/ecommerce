require "ruby_event_store/browser/app"
require "ruby_event_store/process_manager/browser_extension"

Rails.application.routes.draw do
  root "orders#index"

  resources :orders, only: [:index, :show, :new, :edit] do
    collection do
      post :expire
    end
    member do
      post :submit
      post :add_item
      post :remove_item
      post :pay
      post :cancel
      get :edit_discount
      post :update_discount
      post :remove_discount
    end
    resource :shipping_address, only: [:edit, :update]
    resource :billing_address, only: [:edit, :update]
    resource :invoice, only: [:create]
  end

  get "crm", to: "crm#index"

  resources :deals, only: [:index]

  resources :shipments, only: [:index, :show]

  resources :invoices, only: [:show]

  resources :products, only: [:new, :show, :create, :index, :edit, :update] do
    resources :supplies, only: [:new, :create]
    member do
      post :add_future_price, to: "product/future_price#add_future_price", as: "add_future_price"
      post :reset_price_averages, to: "product/price_averages#reset", as: "reset_price_averages"
      post :undo_price_averages_reset, to: "product/price_averages#undo_reset", as: "undo_price_averages_reset"
    end
  end


  resources :coupons, only: [:new, :show, :create, :index]
  resources :time_promotions, only: [:new, :show, :create, :index]

  resources :customers, only: [:new, :create, :index, :update, :show] do
    resource :account, only: [:new, :create], module: :customers
    resource :erasure, only: [:create], module: :customers
  end

  resources :client_orders, only: [:index, :show, :new, :edit, :update, :create], controller: 'client/orders' do
    member do
      post :add_item
      post :remove_item
      post :use_coupon
    end
  end

  resources :available_vat_rates, only: [:new, :create, :index]
  delete "/available_vat_rates", to: "available_vat_rates#destroy"

  namespace :admin do
    resources :stores, only: [:index, :new, :create, :edit, :update]
  end

  post :switch_store, to: "stores#switch"

  post :login, to: "client/clients#login"
  get :logout, to: "client/clients#logout"
  post "client/erase_account", to: "client/clients#erase_account", as: :client_erase_account
  get "clients", to: "client/clients#index"
  get "client/products", to: "client/products#index"
  get "client/inbox", to: "client/inbox#index"
  post "client/inbox/mark_as_read", to: "client/inbox#mark_as_read"

  mount RubyEventStore::Browser::App.for(
    event_store_locator: -> { Rails.configuration.event_store },
    views_root: Rails.root.join("app/views/ruby_event_store_browser"),
    extensions: [RubyEventStore::ProcessManager::BrowserExtension.new]
  ) => "/res", as: "ruby_event_store_browser_app"
end
