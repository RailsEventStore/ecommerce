module TimePromotions
  class Broadcaster
    def call(promotion)
      return unless promotion.saved_change_to_store_id?

      if promotion.store_id_before_last_save
        Turbo::StreamsChannel.broadcast_remove_to("time_promotions", promotion.store_id_before_last_save, target: promotion)
      end

      Turbo::StreamsChannel.broadcast_append_to(
        "time_promotions", promotion.store_id,
        target: "time_promotions_table",
        html: Rendering::Row.call(promotion)
      )
    end
  end
end
