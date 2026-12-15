module Client
  class OrdersController < BaseController
    before_action :verify_order_ownership, except: [:index, :new]
    before_action :load_product, only: [:add_item, :remove_item]

    def index
      render html: ClientOrders::Rendering::OrdersList.build(view_context, current_client_id, current_store_id), layout: true
    end

    def new
      order_id = SecureRandom.uuid
      ActiveRecord::Base.transaction do
        command_bus.(Pricing::DraftOffer.new(order_id))
        command_bus.(Stores::RegisterOffer.new(current_store_id, order_id))
        command_bus.(Crm::AssignCustomerToOrder.new(current_client_id, order_id))
      end
      redirect_to edit_client_order_path(order_id)
    end

    def create
      respond_to_submission(::Orders::SubmitService.new(@order.order_uid, current_client_id).call)
    end

    def show
      render html: ClientOrders::Rendering::ShowOrder.build(view_context, @order), layout: true
    end

    def edit
      render html: ClientOrders::Rendering::EditOrder.build(view_context, @order), layout: true
    end

    def add_item
      order_line = @order.order_lines.find_by(product_id: @product.uid)
      unless Availability.approximately_available?(@product.uid, (order_line&.product_quantity || 0) + 1)
        redirect_to edit_client_order_path(params[:id]),
                    alert: "Product not available in requested quantity!" and return
      end
      ActiveRecord::Base.transaction do
        command_bus.(Pricing::AddPriceItem.new(@order.order_uid, @product.uid, @product.price))
      end
    end

    def remove_item
      ActiveRecord::Base.transaction do
        command_bus.(Pricing::RemovePriceItem.new(@order.order_uid, @product.uid))
      end
    end

    def use_coupon
      coupon = Coupons.find_by_code_for_store(params[:coupon_code], current_store_id)
      ActiveRecord::Base.transaction do
        command_bus.(use_coupon_cmd(@order.order_uid, coupon.uid, coupon.discount))
      end
      flash[:notice] = "Coupon applied!"
      redirect_to edit_client_order_path(params[:id])
    rescue ActiveRecord::RecordNotFound
      flash[:alert] = "Coupon not found!"
      redirect_to edit_client_order_path(params[:id])
    rescue Pricing::NotPossibleToAssignDiscountTwice
      flash[:alert] = "Coupon already used!"
      redirect_to edit_client_order_path(params[:id])
    end

    private

    def verify_order_ownership
      order_id = action_name == "create" ? params.expect(:order_id) : params[:id]
      @order = ClientOrders.orders_for_client(current_client_id, current_store_id).find_by(order_uid: order_id)
      not_found unless @order
    end

    def load_product
      @product = ClientOrders.products_for_store(@order.store_id).find_by!(uid: params.expect(:product_id))
    end

    def respond_to_submission(result)
      case result
      when Pricing::EmptyOrderAcceptanceRejected
        redirect_to edit_client_order_path(params[:order_id]), alert: "You can't submit an empty order"
      when Pricing::OfferRejected
        redirect_to edit_client_order_path(params[:order_id]), alert: "Order can not be submitted! #{Products.product_names_for_ids(result.data.fetch(:unavailable_product_ids)).join(", ")} not available in requested quantity!"
      when Fulfillment::OrderRegistered
        redirect_to client_order_path(params[:order_id]), notice: "Your order has been submitted"
      end
    end

    def use_coupon_cmd(order_id, coupon_id, discount)
      Pricing::UseCoupon.new(order_id, coupon_id, discount)
    end
  end
end
