module TimePromotions
  module Rendering
    class Row
      def self.call(promotion)
        Arbre::Context.new do
          tr id: ActionView::RecordIdentifier.dom_id(promotion) do
            td promotion.label
            td promotion.discount
            td promotion.start_time.strftime("%Y-%m-%d %H:%M")
            td promotion.end_time.strftime("%Y-%m-%d %H:%M")
          end
        end
      end
    end
  end
end
