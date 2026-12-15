require_relative "../test_helper"

class ClientOrdersTest < InMemoryRESIntegrationTestCase
  include ActionView::Helpers::NumberHelper

  def setup
    super
    Rails.configuration.payment_gateway.call.reset
    @store_id = register_store("Test Store")
    add_available_vat_rate(10)
  end

  def test_happy_path
    arkency_id = register_customer("Arkency")
    async_remote_id = register_product("Async Remote", 39, 10)
    fearless_id = register_product("Fearless Refactoring", 49, 10)

    get "/clients"
    assert_select("button", { count: 0, text: "Log out" })
    assert_select("button", "Login")
    assert_select("select#client option[value='#{arkency_id}']", "Arkency")

    login(arkency_id)
    assert_select("h1", "Arkency")
    assert_select("p", "No orders to display.")

    order_id = create_client_order
    add_item_to_basket_for_order(async_remote_id, order_id)
    get "/client_orders/#{order_id}/edit"
    assert_match(
      /#{Regexp.escape(remove_item_client_order_path(id: order_id, product_id: async_remote_id))}/,
      response.body
    )
    assert_no_match(
      /#{Regexp.escape(remove_item_client_order_path(id: order_id, product_id: fearless_id))}/,
      response.body
    )

    submit_order_for_customer(arkency_id, order_id)
    get "/client_orders"
    order_price =
      number_to_currency(Orders.find_order_in_store(order_id, @store_id).discounted_value)

    assert_select("td", "Submitted")
    assert_select("td", order_price)

    pay_order(order_id)
    get "/client_orders"
    assert_select("td", "Paid")

    cancel_submitted_order_for_customer(arkency_id)
    get "/client_orders"
    assert_select("td", "Cancelled")

    assert_select("button", "Log out")
    get "/logout"
    follow_redirect!
    assert_select("button", "Login")
    assert_select("select#client option[value='#{arkency_id}']", "Arkency")
  end

  def test_switching_stores_revokes_access_to_the_basket
    owner = register_customer
    login(owner)
    product_id = register_product("Book", 39, 10)
    order_id = create_client_order
    assert_select("turbo-cable-stream-source[signed-stream-name]", count: 1)
    as_client_add_item_to_basket_for_order(product_id, order_id)

    post(switch_store_path, params: { store_id: register_store("Other store") })
    get(edit_client_order_path(order_id))
    assert_redirected_to(clients_path)
    login(register_customer("Other customer"))
    assert_inaccessible_order(order_id, product_id)

    post(switch_store_path, params: { store_id: @store_id })
    login(owner)
    get(edit_client_order_path(order_id))
    assert_select("#client_orders_#{product_id}_product_quantity", "1")
    assert_select("turbo-cable-stream-source[signed-stream-name]", count: 1)
  end

  def test_another_client_cannot_read_or_change_a_basket_in_the_same_store
    login(register_customer("Owner"))
    product_id = register_product("Book", 39, 10)
    order_id = create_client_order
    as_client_add_item_to_basket_for_order(product_id, order_id)
    visit_client_orders
    assert_select("a[href=?]", edit_client_order_path(order_id), "Not submitted")
    assert_orders_summary("$0.00")

    login(register_customer("Other customer"))
    assert_inaccessible_order(order_id, product_id)
  end

  def test_admin_draft_is_inaccessible_until_assigned_to_the_client
    customer_id = register_customer
    login(customer_id)
    product_id = register_product("Book", 39, 10)
    order_id = create_order
    add_product_to_basket(order_id, product_id)
    assert_inaccessible_order(order_id, product_id)

    submit_order(customer_id, order_id)
    get(client_order_path(order_id))
    assert_response(:success)
    assert_select("td", "Book")

    login(register_customer("Other customer"))
    get(client_order_path(order_id))
    assert_response(:not_found)
  end

  def test_basket_only_offers_and_accepts_products_from_its_store
    owner = register_customer
    register_product("Book", 39, 10)
    post(switch_store_path, params: { store_id: register_store("Other store") })
    product_id = register_product("Course", 29, 10)
    post(switch_store_path, params: { store_id: @store_id })

    login(owner)
    order_id = create_client_order
    assert_select("td", "Book")
    assert_select("td", text: "Course", count: 0)
    post(add_item_client_order_path(order_id), params: { product_id: product_id })
    assert_response(:not_found)
    post(remove_item_client_order_path(order_id), params: { product_id: product_id })
    assert_response(:not_found)
    post(add_item_order_path(order_id), params: { product_id: product_id })
    assert_response(:not_found)
    post(remove_item_order_path(order_id), params: { product_id: product_id })
    assert_response(:not_found)
  end

  def test_orders_and_paid_totals_are_per_store
    customer_id = register_customer
    login(customer_id)
    order_and_pay(customer_id, register_product("Book", 39, 10))
    post(switch_store_path, params: { store_id: register_store("Other store") })
    other_customer_id = register_customer("Other customer")
    login(other_customer_id)
    assert_select("p", "No orders to display.")
    order_and_pay(other_customer_id, register_product("Course", 29, 10))
    visit_client_orders
    assert_select("td", text: "Paid", count: 1)
    assert_orders_summary("$29.00")

    post(switch_store_path, params: { store_id: @store_id })
    login(customer_id)
    assert_orders_summary("$39.00")
    visit_customer_page(customer_id)
    assert_select("td", text: "Paid", count: 1)
    assert_orders_summary("$39.00")
  end

  def test_creating_order_as_client
    arkency_id = register_customer("Arkency")
    async_remote_id = register_product("Async Remote", 39, 10)

    get "/clients"
    login(arkency_id)
    order_id = create_client_order
    as_client_add_item_to_basket_for_order(async_remote_id, order_id)
    as_client_submit_order_for_customer(order_id)
    assert_select("#notice", "Your order has been submitted")
    get "/client_orders"
    order_price =
      number_to_currency(Orders.find_order_in_store(order_id, @store_id).discounted_value)
    assert_select("td", "Submitted")
    assert_select("td", order_price)
  end

  def test_paid_orders_summary
    customer_id = register_customer("Customer Shop")
    product_1_id = register_product("Fearless Refactoring", 4, 10)
    product_2_id = register_product("Asycn Remote", 3, 10)

    login(customer_id)
    visit_client_orders
    assert_select "Total paid orders", false

    order_and_pay(customer_id, product_1_id, product_2_id)
    visit_client_orders

    assert_orders_summary("$7.00")

    order_and_pay(customer_id, product_1_id)
    visit_client_orders

    assert_orders_summary("$11.00")
  end

  def test_adding_the_same_product_twice_bug
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)

    login(customer_id)
    visit_client_orders

    order_id = create_client_order
    as_client_add_item_to_basket_for_order(product_id, order_id)
    as_client_add_item_to_basket_for_order(product_id, order_id)
    assert_equal(204, response.status)
  end

  def test_three_plus_one_reward_changes_as_client_updates_basket
    customer_id = register_customer("Customer Shop")
    cheaper_product_id = register_product("Cheaper", 10, 10)
    product_id = register_product("Product", 20, 10)
    supply_product(cheaper_product_id, 1)
    supply_product(product_id, 4)
    login(customer_id)
    order_id = create_client_order

    3.times { as_client_add_item_to_basket_for_order(product_id, order_id) }
    assert_no_three_plus_one_reward(order_id)

    as_client_add_item_to_basket_for_order(product_id, order_id)
    assert_three_plus_one_reward(order_id, "$20.00")

    as_client_add_item_to_basket_for_order(cheaper_product_id, order_id)
    assert_three_plus_one_reward(order_id, "$10.00")

    post "/client_orders/#{order_id}/remove_item?product_id=#{cheaper_product_id}"
    assert_three_plus_one_reward(order_id, "$20.00")

    post "/client_orders/#{order_id}/remove_item?product_id=#{product_id}"
    assert_no_three_plus_one_reward(order_id)
  end

  def test_three_plus_one_reward_on_submitted_client_order
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Product", 20, 10)
    supply_product(product_id, 4)
    login(customer_id)
    order_id = create_client_order

    4.times { as_client_add_item_to_basket_for_order(product_id, order_id) }
    register_coupon("Ten percent", "ten", 10)
    as_client_use_coupon(order_id, "ten")
    get "/client_orders/#{order_id}/edit"
    assert_select("tbody tr", text: /Product/) do
      assert_select("td", "$80.00")
      assert_select("td", "$54.00")
    end
    assert_select("tfoot tr", text: /You save/) { assert_select("td", "$26.00") }
    as_client_submit_order_for_customer(order_id)

    assert_select("tfoot tr", text: /3\+1 — cheapest item free/) do
      assert_select("td", "-$20.00")
    end
    assert_select("tfoot tr", text: /Total/) do
      assert_select("td", "$54.00")
    end
    assert_select("tbody tr", text: /Product/) { assert_select("td", "$54.00") }
    assert_select("tfoot tr", text: /Before discounts/) { assert_select("td", "$80.00") }
    assert_select("tfoot tr", text: /You save/) { assert_select("td", "$26.00") }
  end

  def test_adding_product_which_is_not_available_anymore
    customer_1_id = register_customer("Arkency")
    customer_2_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)

    supply_product(product_id, 1)
    session_1 = login_as(customer_1_id)
    session_2 = login_as(customer_2_id)

    session_1.get "/client_orders"
    session_2.get "/client_orders"

    session_1.get "/client_orders/new"
    session_1.follow_redirect!
    order_1_id = session_1.request.path.split("/")[2]
    session_1.post "/client_orders/#{order_1_id}/add_item?product_id=#{product_id}"
    submit_order_for_customer(customer_1_id, order_1_id)
    pay_order(order_1_id)

    session_2.get "/client_orders/new"
    session_2.follow_redirect!
    order_2_id = session_2.request.path.split("/")[2]
    session_2.post "/client_orders/#{order_2_id}/add_item?product_id=#{product_id}"

    assert session_2.redirect?
    assert session_2.response.location.include?(
             "/client_orders/#{order_2_id}/edit"
           )
    assert_equal "Product not available in requested quantity!",
                 session_2.flash[:alert]
  end

  def test_adding_product_which_is_not_available_in_requested_quantity
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)

    supply_product(product_id, 1)
    login(customer_id)
    visit_client_orders

    order_id = create_client_order
    as_client_add_item_to_basket_for_order(product_id, order_id)
    as_client_add_item_to_basket_for_order(product_id, order_id)

    assert_redirected_to "/client_orders/#{order_id}/edit"
    assert_equal "Product not available in requested quantity!", flash[:alert]
  end

  def test_empty_order_cannot_be_submitted
    customer_id = register_customer("Customer Shop")

    login(customer_id)
    visit_client_orders

    order_id = create_client_order
    assert_no_changes -> { ClientOrders.orders_for_client(customer_id, @store_id).count } do
      as_client_submit_order_for_customer(order_id)
    end

    assert_select "#alert", "You can't submit an empty order"
  end

  def test_shows_out_of_stock_badge
    shopify_id = register_customer("Shopify")
    async_remote_id = register_product("Async Remote", 39, 10)

    supply_product(async_remote_id, 1)
    login(shopify_id)
    order_id = create_client_order

    assert_select "td span", text: "out of stock", count: 0

    as_client_add_item_to_basket_for_order(async_remote_id, order_id)
    as_client_submit_order_for_customer(order_id)

    get "/client_orders/new"
    follow_redirect!

    assert_select "td span", "out of stock"
  end

  def test_current_time_promotion_is_applied
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)
    create_current_time_promotion

    login(customer_id)
    visit_client_orders

    get "/client_orders/new"
    follow_redirect!
    order_id = retrieve_order_id_from_url

    as_client_add_item_to_basket_for_order(product_id, order_id)
    as_client_submit_order_for_customer(order_id)

    assert_select "tr td", "50.0%"
    assert_select "tr td", "$2.00"
  end

  def test_using_coupon_applies_discount
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)
    register_coupon("Coupon", "coupon10", 10)

    login(customer_id)
    visit_client_orders

    order_id = create_client_order
    as_client_add_item_to_basket_for_order(product_id, order_id)
    as_client_use_coupon(order_id, "COUPON10")

    assert_select "#notice", "Coupon applied!"

    as_client_submit_order_for_customer(order_id)

    assert_select "tr td", "$3.60"
  end

  def test_using_coupon_with_wrong_code
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)
    register_coupon("Coupon", "coupon10", 10)

    login(customer_id)
    visit_client_orders

    order_id = create_client_order
    as_client_add_item_to_basket_for_order(product_id, order_id)
    as_client_use_coupon(order_id, "WRONGCODE")

    assert_select "#alert", "Coupon not found!"
  end

  def test_using_coupon_twice
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)
    register_coupon("Coupon", "coupon10", 10)

    login(customer_id)
    visit_client_orders

    order_id = create_client_order
    as_client_add_item_to_basket_for_order(product_id, order_id)
    as_client_use_coupon(order_id, "COUPON10")
    as_client_use_coupon(order_id, "COUPON10")

    assert_select "#alert", "Coupon already used!"
  end

  def test_shows_estimated_final_price_including_discounts
    customer_id = register_customer("Customer Shop")
    product_id = register_product("Fearless Refactoring", 4, 10)
    register_coupon("Coupon", "coupon10", 10)
    time_promotion_end_time = Time.current + 1.day
    create_current_time_promotion(discount: 50, end_time: time_promotion_end_time)

    login(customer_id)
    visit_client_orders

    get "/client_orders/new"
    follow_redirect!
    order_id = retrieve_order_id_from_url

    as_client_add_item_to_basket_for_order(product_id, order_id)
    as_client_use_coupon(order_id, "COUPON10")

    assert_order_final_price_with_discounts("$4.00", "10.0%", "50%", "$1.60", time_promotion_end_time)
  end

  private

  def assert_inaccessible_order(order_id, product_id)
    visit_client_orders
    assert_select("p", "No orders to display.")
    get(client_order_path(order_id))
    assert_response(:not_found)
    get(edit_client_order_path(order_id))
    assert_response(:not_found)
    assert_select("turbo-cable-stream-source", count: 0)
    post(add_item_client_order_path(order_id), params: { product_id: product_id })
    assert_response(:not_found)
    post(remove_item_client_order_path(order_id), params: { product_id: product_id })
    assert_response(:not_found)
    post(use_coupon_client_order_path(order_id), params: { coupon_code: "ten" })
    assert_response(:not_found)
    post(client_orders_path, params: { id: create_client_order, order_id: order_id })
    assert_response(:not_found)
  end

  def assert_three_plus_one_reward(order_id, saving)
    get "/client_orders/#{order_id}/edit"
    assert_select("tr#client_orders_#{order_id}_free_product_saving_row") do
      assert_select("td", "3+1 — cheapest item free")
      assert_select("td", "-#{saving}")
    end
  end

  def assert_no_three_plus_one_reward(order_id)
    get "/client_orders/#{order_id}/edit"
    assert_select("tr#client_orders_#{order_id}_free_product_saving_row:empty")
  end

  def submit_order_for_customer(customer_id, order_id)
    post "/orders/#{order_id}/submit", params: { customer_id: customer_id }
    follow_redirect!
  end

  def add_item_to_basket_for_order(async_remote_id, order_id)
    post "/orders/#{order_id}/add_item?product_id=#{async_remote_id}"
  end

  def as_client_submit_order_for_customer(order_id)
    post "/client_orders", params: { order_id: order_id }
    follow_redirect!
  end

  def as_client_add_item_to_basket_for_order(async_remote_id, order_id)
    post "/client_orders/#{order_id}/add_item?product_id=#{async_remote_id}"
  end

  def as_client_use_coupon(order_id, code)
    post "/client_orders/#{order_id}/use_coupon", params: { coupon_code: code }
    follow_redirect!
  end

  def cancel_order(order_id)
    post "/orders/#{order_id}/cancel"
  end

  def cancel_submitted_order_for_customer(customer_id)
    anti_if = register_product("Anti If", 99, 10)
    order_id = create_order

    add_item_to_basket_for_order(anti_if, order_id)
    add_item_to_basket_for_order(anti_if, order_id)
    submit_order_for_customer(customer_id, order_id)
    cancel_order(order_id)
  end

  def order_and_pay(customer_id, *product_ids)
    order_id = create_client_order
    product_ids.each do |product_id|
      as_client_add_item_to_basket_for_order(product_id, order_id)
    end
    submit_order_for_customer(customer_id, order_id)
    pay_order(order_id)
  end

  def assert_orders_summary(summary)
    assert_select "tr" do
      assert_select "td:nth-child(1)", "Total paid orders"
      assert_select "td:nth-child(2)", summary
    end
  end

  def assert_order_final_price_with_discounts(before_discounts, coupon, time_promotion, after_discounts, time_promotion_end_time)
    assert_select "tr" do
      assert_select "td", "Before discounts"
      assert_select "td", before_discounts
      assert_select "td", "Coupon discount"
      assert_select "td", coupon
      assert_select "td", "Promotion: Last Minute (if you buy before #{time_promotion_end_time})"
      assert_select "td", time_promotion
      assert_select "td", "Total"
      assert_select "td", after_discounts
    end
  end

  def update_price(product_id, new_price)
    patch "/products/#{product_id}",
          params: {
            "authenticity_token" => "[FILTERED]",
            "product_id" => product_id,
            :price => new_price
          }
  end

  def login_as(client_id)
    open_session { |sess| sess.post "/login", params: { client_id: client_id } }
  end

  def create_current_time_promotion(discount: 50, start_time: Time.current - 1.day, end_time: Time.current + 1.day)
    post "/time_promotions", params: {
      label: "Last Minute",
      discount: discount,
      start_time: start_time,
      end_time: end_time
    }
  end

  def retrieve_order_id_from_url
    request.path.split('/')[2]
  end
end
