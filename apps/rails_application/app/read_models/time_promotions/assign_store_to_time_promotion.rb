module TimePromotions
  class AssignStoreToTimePromotion
    def call(event)
      Broadcaster.new.call(
        TimePromotion.update!(event.data.fetch(:time_promotion_id), store_id: event.data.fetch(:store_id))
      )
    end
  end
end
