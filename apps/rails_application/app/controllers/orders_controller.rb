class OrdersController < ApplicationController
  before_action :verify_order_ownership, except: [:index, :new, :expire]
  before_action :load_product, only: [:add_item, :remove_item]

  def index
    @orders = Orders.paginated_orders(params[:page], current_store_id)
  end

  def show
    @order_header = OrderHeader.find_by_uid(params.fetch(:id))
  end

  def new
    order_id = SecureRandom.uuid
    ActiveRecord::Base.transaction do
      command_bus.(Pricing::DraftOffer.new(order_id))
      command_bus.(Stores::RegisterOffer.new(current_store_id, order_id))
    end
    redirect_to edit_order_path(order_id)
  end

  def edit
    @order_id = params[:id]
    @products = Products.products_for_store(current_store_id)
    @customers = Customers.customers_for_store(current_store_id)
    @time_promotions = Orders.current_time_promotions_for_store(current_store_id)

    render :edit,
           locals: {
             discounted_value: @order.discounted_value || 0,
             total_value: @order.total_value || 0,
             percentage_discount: @order.percentage_discount
           }
  end

  def edit_discount
    @order_id = params[:id]
  end

  def update_discount
    if @order.percentage_discount
      command_bus.(Pricing::ChangePercentageDiscount.new(params[:id], params[:amount]))
    else
      command_bus.(Pricing::SetPercentageDiscount.new(params[:id], params[:amount]))
    end

    redirect_to edit_order_path(params[:id])
  end

  def remove_discount
    command_bus.(Pricing::RemovePercentageDiscount.new(params[:id]))

    redirect_to edit_order_path(params[:id])
  end

  def add_item
    read_model = Orders.find_order_line(order_uid: params[:id], product_id: params[:product_id])
    unless Availability.approximately_available?(params[:product_id], (read_model&.quantity || 0) + 1)
      redirect_to edit_order_path(params[:id]),
                  alert: "Product not available in requested quantity!" and return
    end
    ActiveRecord::Base.transaction do
      command_bus.(Pricing::AddPriceItem.new(params[:id], @product.id, @product.price))
    end
    head :ok
  end

  def remove_item
    ActiveRecord::Base.transaction do
      command_bus.(Pricing::RemovePriceItem.new(params[:id], @product.id))
    end
    head :ok
  end

  def submit
    respond_to_submission(Orders::SubmitService.new(params[:id], params[:customer_id]).call)
  rescue Crm::Customer::NotExists
    redirect_to order_path(params[:id]), alert: "Order can not be submitted! Customer does not exist."
  end

  def expire
    OrderHeader.draft_orders(current_store_id).find_each { |order| command_bus.(Pricing::ExpireOffer.new(order.uid)) }
    redirect_to root_path
  end

  def pay
    ActiveRecord::Base.transaction do
      authorize_payment(params[:id])
      capture_payment(params[:id])
      flash[:notice] = "Order paid successfully"
    rescue Payments::Payment::AlreadyAuthorized
      flash[:alert] = "Payment was already authorized"
    rescue Payments::Payment::AlreadyCaptured
      flash[:alert] = "Payment was already captured"
    rescue Payments::Payment::NotAuthorized
      flash[:alert] = "Payment wasn't yet authorized"
    rescue Fulfillment::Order::InvalidState
      flash[:alert] = "Order is not in a valid state for payment"
    end
    redirect_to orders_path
  end

  def cancel
    command_bus.(Fulfillment::CancelOrder.new(params[:id]))
    redirect_to root_path, notice: "Order cancelled"
  end

  private

  def respond_to_submission(result)
    case result
    when Pricing::EmptyOrderAcceptanceRejected
      redirect_to edit_order_path(params[:id]), alert: "You can't submit an empty order"
    when Pricing::OfferRejected
      redirect_to edit_order_path(params[:id]), alert: "Order can not be submitted! #{Products.product_names_for_ids(result.data.fetch(:unavailable_product_ids)).join(", ")} not available in requested quantity!"
    when Fulfillment::OrderRegistered
      redirect_to order_path(params[:id]), notice: "Your order has been submitted"
    end
  end

  def verify_order_ownership
    verify_order_in_store(params[:id])
  end

  def load_product
    @product = Products.products_for_store(current_store_id).find(params.expect(:product_id))
  end

  def authorize_payment(order_id)
    command_bus.call(authorize_payment_cmd(order_id))
  end

  def capture_payment(order_id)
    command_bus.call(capture_payment_cmd(order_id))
  end

  def authorize_payment_cmd(order_id)
    Payments::AuthorizePayment.new(order_id)
  end

  def capture_payment_cmd(order_id)
    Payments::CapturePayment.new(order_id)
  end

end
