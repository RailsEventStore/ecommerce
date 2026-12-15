module TimePromotions
  class CreateTimePromotion
    def call(event)
      TimePromotion.create!(record_attributes(event))
    end

    private

    def record_attributes(event)
      event.data.slice(:discount, :start_time, :end_time, :label).merge(id: event.data.fetch(:time_promotion_id))
    end
  end
end
