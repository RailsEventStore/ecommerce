module PriceAverageLast30Days
  class PriceAverage < ApplicationRecord
    self.table_name = "price_averages_last_30_days"
  end

  private_constant :PriceAverage

  def self.average_price(product_id)
    PriceAverage.where(product_id: product_id).pick(:average)
  end

  def self.reset(event_store, product_id)
    RecalculateAverage.new(event_store).reset(product_id)
  end

  def self.undo_reset(event_store, product_id)
    RecalculateAverage.new(event_store).undo_reset(product_id)
  end

  class Configuration
    def call(event_store)
      event_store.subscribe(RecalculateAverage.new(event_store), to: [Pricing::PriceSet])
    end
  end

  class RecalculateAverage
    def initialize(event_store)
      @event_store = event_store
    end

    def call(event)
      product_id = event.data.fetch(:product_id)
      @event_store.link_event_to_stream(event, stream_name(product_id))
      keep_prices_of_last_30_days(product_id) unless @event_store.stream_metadata(stream_name(product_id)).retention?
      recalculate(product_id)
    end

    def reset(product_id)
      @event_store.soft_delete_stream(stream_name(product_id))
      recalculate(product_id)
    end

    def undo_reset(product_id)
      missing = @event_store.restore_stream(stream_name(product_id)).missing
      recalculate(product_id)
      missing
    end

    private

    def keep_prices_of_last_30_days(product_id)
      @event_store.set_stream_metadata(stream_name(product_id), max_age: 30 * 24 * 3600)
    end

    def recalculate(product_id)
      prices = prices(product_id)
      PriceAverage.where(product_id: product_id).delete_all
      PriceAverage.create!(product_id: product_id, average: prices.sum / prices.size) if prices.any?
    end

    def prices(product_id)
      @event_store.read.stream(stream_name(product_id)).map { |price_set| price_set.data.fetch(:price) }
    end

    def stream_name(product_id)
      "PriceAverageLast30Days$#{product_id}"
    end
  end
end
