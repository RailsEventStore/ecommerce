module Processes
  class Configuration

    def call(event_store, command_bus)
      enable_coupon_discount_process(event_store, command_bus)
      notify_payments_about_order_total_value(event_store, command_bus)
      enable_shipment_sync(event_store, command_bus)
      set_invoice_payment_date_when_order_confirmed(event_store, command_bus)
      enable_product_name_sync(event_store, command_bus)
      enable_product_name_moderation_process(event_store, command_bus)
      confirm_order_on_payment_captured(event_store, command_bus)
      enable_apply_time_promotion_process(event_store, command_bus)

      enable_release_payment_on_order_expiration(event_store, command_bus)
      enable_shipment_process(event_store, command_bus)
      enable_reservation_process(event_store, command_bus)
      enable_order_acceptance_process(event_store, command_bus)
      enable_welcome_message_process(event_store, command_bus)
      enable_total_order_value_process(event_store, command_bus)
      enable_three_plus_one_free_process(event_store, command_bus)
      enable_invoice_generation_process(event_store, command_bus)
      close_finished_orders(event_store)
      erase_customer_data(event_store)
    end

    private

    def erase_customer_data(event_store)
      event_store.subscribe(
        CustomerErasure.new(event_store),
        to: [Crm::CustomerErased, Authentication::AccountConnectedToClient, Communication::MessageSent]
      )
    end

    def close_finished_orders(event_store)
      event_store.subscribe(
        CloseFinishedOrder.new(event_store),
        to: [Fulfillment::OrderConfirmed, Fulfillment::OrderCancelled]
      )
    end

    def enable_shipment_process(event_store, command_bus)
      event_store.subscribe(
        ShipmentProcess.new.with(event_store: event_store, command_bus: command_bus),
        to: ShipmentProcess.subscribed_events
      )
    end

    def enable_shipment_sync(event_store, command_bus)
      SyncShipmentFromPricing.new(event_store, command_bus)
    end

    def notify_payments_about_order_total_value(event_store, command_bus)
      NotifyPaymentsAboutOrderValue.new(event_store, command_bus)
    end

    def confirm_order_on_payment_captured(event_store, command_bus)
      event_store.subscribe(
        ConfirmOrderOnPaymentCaptured.new(command_bus),
        to: [Payments::PaymentCaptured]
      )
    end

    def enable_release_payment_on_order_expiration(event_store, command_bus)
      event_store.subscribe(
        ReleasePaymentOnOrderExpiration.new.with(event_store: event_store, command_bus: command_bus),
        to: [
          Pricing::OfferExpired,
          Fulfillment::OrderRegistered,
          Fulfillment::OrderConfirmed,
          Payments::PaymentAuthorized,
          Payments::PaymentReleased
        ]
      )
    end

    def enable_product_name_moderation_process(event_store, command_bus)
      event_store.subscribe(
        ProductNameModeration.new(command_bus),
        to: [
          ProductCatalog::ProductNameChangeRequested,
          ProductCatalog::ProductNameApproved
        ]
      )
    end

    def enable_product_name_sync(event_store, command_bus)
      event_store.subscribe(
        ->(event) do
          command_bus.call(
            Invoicing::SetProductNameDisplayedOnInvoice.new(
              event.data.fetch(:product_id),
              event.data.fetch(:name)
            )
          )
        end,
        to: [ProductCatalog::ProductNamed]
      )
    end

    def set_invoice_payment_date_when_order_confirmed(event_store, command_bus)
      event_store.subscribe(
        ->(event) do
          command_bus.call(
            Invoicing::SetPaymentDate.new(
              event.data.fetch(:order_id),
              Time.zone.at(event.metadata.fetch(:timestamp)).to_date
            )
          )
        end,
        to: [Fulfillment::OrderConfirmed]
      )
    end

    def enable_three_plus_one_free_process(event_store, command_bus)
      event_store.subscribe(
        ThreePlusOneFree.new.with(event_store: event_store, command_bus: command_bus),
        to: ThreePlusOneFree.subscribed_events
      )
    end

    def enable_reservation_process(event_store, command_bus)
      event_store.subscribe(
        ReservationProcess.new.with(event_store: event_store, command_bus: command_bus),
        to: ReservationProcess.subscribed_events
      )
    end

    def enable_order_acceptance_process(event_store, command_bus)
      event_store.subscribe(
        OrderAcceptance.new.with(event_store: event_store, command_bus: command_bus),
        to: OrderAcceptance.subscribed_events
      )
    end

    def enable_coupon_discount_process(event_store, command_bus)
      Infra::Process.new(event_store, command_bus)
                    .call(Pricing::CouponUsed, [:order_id, :discount],
                          Pricing::SetPercentageDiscount)
    end

    def enable_welcome_message_process(event_store, command_bus)
      event_store.subscribe(
        WelcomeMessageProcess.new(event_store, command_bus),
        to: [Crm::CustomerRegistered]
      )
    end

    def enable_total_order_value_process(event_store, command_bus)
      event_store.subscribe(
        TotalOrderValue.new.with(event_store: event_store, command_bus: command_bus),
        to: TotalOrderValue.subscribed_events
      )
    end

    def enable_invoice_generation_process(event_store, command_bus)
      event_store.subscribe(
        InvoiceGeneration.new.with(event_store: event_store, command_bus: command_bus),
        to: InvoiceGeneration.subscribed_events
      )
    end

    def enable_apply_time_promotion_process(event_store, command_bus)
      event_store.subscribe(
        ApplyTimePromotion.new.with(event_store: event_store, command_bus: command_bus),
        to: ApplyTimePromotion.subscribed_events
      )
    end
  end
end
