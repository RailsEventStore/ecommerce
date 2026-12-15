require "test_helper"

module TimePromotions
  class AssignStoreToTimePromotionTest < InMemoryTestCase
    include ActionCable::TestHelper
    cover "TimePromotions*"

    def configure(event_store, _command_bus)
      TimePromotions::Configuration.new.call(event_store)
    end

    def test_broadcasts_the_row_only_to_the_registered_store
      event_store.publish(time_promotion_created)
      event_store.publish(time_promotion_registered_in_store)

      assert_equal([time_promotion_id], TimePromotions.time_promotions_for_store(store_id).map(&:id))
      assert_no_broadcasts("time_promotions")
      assert_no_broadcasts("time_promotions:#{other_store_id}")
      assert_promotion_appended(updates_for(store_id).sole)
    end

    def test_does_not_broadcast_before_store_registration
      event_store.publish(time_promotion_created)

      assert_equal([time_promotion_id], TimePromotions.time_promotions_for_store(nil).map(&:id))
      assert_no_broadcasts("time_promotions")
      assert_no_broadcasts("time_promotions:#{store_id}")
    end

    def test_moves_the_row_when_registered_in_a_different_store
      event_store.publish(time_promotion_created)
      event_store.publish(time_promotion_registered_in_store)
      event_store.publish(time_promotion_registered_in_store(other_store_id))

      assert_empty(TimePromotions.time_promotions_for_store(store_id))
      assert_equal([time_promotion_id], TimePromotions.time_promotions_for_store(other_store_id).map(&:id))
      assert_equal(["append", "remove"], updates_for(store_id).map { |stream| stream["action"] })
      assert_equal(row_id, updates_for(store_id).last["target"])
      assert_promotion_appended(updates_for(other_store_id).sole)
    end

    def test_repeated_registration_does_not_add_another_row
      event_store.publish(time_promotion_created)
      event_store.publish(time_promotion_registered_in_store)
      event_store.publish(time_promotion_registered_in_store)

      assert_broadcasts("time_promotions:#{store_id}", 1)
    end

    private

    def updates_for(id)
      capture_turbo_stream_broadcasts(["time_promotions", id])
    end

    def row_id
      "time_promotions_time_promotion_#{time_promotion_id}"
    end

    def assert_promotion_appended(stream)
      assert_equal("append", stream["action"])
      assert_equal("time_promotions_table", stream["target"])
      assert_equal(row_id, stream.at_css("template tr")["id"])
      assert_equal(["Books & <Courses>", "10", "2026-06-01 10:15", "2026-06-02 12:30"], stream.css("td").map(&:text))
    end

    def event_store
      Rails.configuration.event_store
    end

    def time_promotion_id
      @time_promotion_id ||= SecureRandom.uuid
    end

    def store_id
      @store_id ||= SecureRandom.uuid
    end

    def other_store_id
      @other_store_id ||= SecureRandom.uuid
    end

    def time_promotion_created
      Pricing::TimePromotionCreated.new(
        data: {
          time_promotion_id: time_promotion_id,
          discount: 10,
          start_time: Time.zone.local(2026, 6, 1, 10, 15),
          end_time: Time.zone.local(2026, 6, 2, 12, 30),
          label: "Books & <Courses>"
        }
      )
    end

    def time_promotion_registered_in_store(id = store_id)
      Stores::TimePromotionRegistered.new(data: { time_promotion_id: time_promotion_id, store_id: id })
    end
  end
end
