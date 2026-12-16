module PriceAverageLast30Days
  class PriceAverage < ApplicationRecord
    self.table_name = "price_averages_last_30_days"
  end

  private_constant :PriceAverage

  def self.average_price(product_id)
    PriceAverage.where(product_id: product_id).pick(:average)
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
      @event_store.link_event_to_stream(event, stream_name(event))
      keep_prices_of_last_30_days(event) unless @event_store.stream_metadata(stream_name(event)).retention?
      PriceAverage.upsert({ product_id: event.data.fetch(:product_id), average: average(event) }, unique_by: :product_id)
    end

    private

    def keep_prices_of_last_30_days(event)
      @event_store.set_stream_metadata(stream_name(event), max_age: 30 * 24 * 3600)
    end

    def average(event)
      prices(event).sum / prices(event).size
    end

    def prices(event)
      @event_store.read.stream(stream_name(event)).map { |price_set| price_set.data.fetch(:price) }
    end

    def stream_name(event)
      "PriceAverageLast30Days$#{event.data.fetch(:product_id)}"
    end
  end
end
