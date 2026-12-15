
require "test_helper"

class TimePromotionsTest < InMemoryRESIntegrationTestCase
  def test_subscribes_only_to_the_selected_store
    register_store("Bookstore")
    post(switch_store_path, params: { store_id: register_store("Courses") })

    get(time_promotions_path)

    assert_select("turbo-cable-stream-source", count: 1) do |sources|
      assert_equal("time_promotions:#{cookies[:current_store_id]}", Turbo::StreamsChannel.verified_stream_name(sources.first["signed-stream-name"]))
    end
    assert_select("tbody#time_promotions_table")
  end

  def test_happy_path
    cookies[:timezone] = "Europe/Warsaw"
    register_store("Test Store")

    post "/time_promotions", params: {
      label: "Last Minute June 2022",
      discount: "50",
      start_time: "2022-06-30 15:00",
      end_time: "2022-07-01 00:00"
    }
    follow_redirect!
    assert_response :success

    assert_select("p", "Time promotion was successfully created")

    post "/time_promotions", params: {
      label: "Black Monday July 2022",
      discount: "40",
      start_time: "2022-07-04 01:00:00",
      end_time: "2022-07-05 00:00:00"
    }
    follow_redirect!
    assert_response :success

    assert_select("p", "Time promotion was successfully created")

    get "/time_promotions"
    assert_select("td", "Last Minute June 2022")
    assert_select("td", "50")
    assert_select("td", "2022-06-30 15:00")
    assert_select("td", "2022-07-01 00:00")

    assert_select("td", "Black Monday July 2022")
    assert_select("td", "40")
    assert_select("td", "2022-07-04 01:00")
    assert_select("td", "2022-07-05 00:00")
  end
end
