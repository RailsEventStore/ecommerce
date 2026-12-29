module Product
  class PriceAveragesController < ApplicationController
    def reset
      PriceAverageLast10.reset(event_store, params[:id])
      PriceAverageLast30Days.reset(event_store, params[:id])
      redirect_to product_path(params[:id]), notice: "Price averages were reset"
    end

    def undo_reset
      missing = PriceAverageLast10.undo_reset(event_store, params[:id]) + PriceAverageLast30Days.undo_reset(event_store, params[:id])
      redirect_to product_path(params[:id]), notice: undo_reset_notice(missing)
    end

    private

    def undo_reset_notice(missing)
      return "Price averages were restored" if missing.zero?
      "Price averages were restored without #{missing} prices already removed for good"
    end
  end
end
