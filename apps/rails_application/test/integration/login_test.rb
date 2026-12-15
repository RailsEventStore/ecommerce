require "test_helper"

class LoginTest < InMemoryRESIntegrationTestCase

  def setup
    super
    @store_id = register_store("Store 1")
  end

  def test_only_clients_from_the_selected_store_can_log_in
    client_id = register_customer("First store client")
    password = SecureRandom.hex(16)
    set_password(client_id, password)
    post(switch_store_path, params: { store_id: register_store("Store 2") })
    get(clients_path)
    assert_select("p", "No customers in this store.")
    assert_select("button", text: "Login", count: 0)

    local_id = register_customer("Local client")
    get(clients_path)
    assert_select("select#client option", count: 1)
    assert_select("select#client option[value=?]", local_id, "Local client")

    ["", password].each do |submitted_password|
      post(login_path, params: { client_id: client_id, password: submitted_password })
      assert_response(:not_found)
      get(client_orders_path)
      assert_redirected_to(clients_path)
    end

    login(local_id)
    assert_select("h1", "Local client")
  end

  def test_switching_back_does_not_restore_a_previous_session
    login(register_customer)
    post(switch_store_path, params: { store_id: @store_id })
    get(client_orders_path)
    assert_response(:success)
    post(switch_store_path, params: { store_id: register_store("Store 2") })
    post(switch_store_path, params: { store_id: @store_id })
    get(client_orders_path)
    assert_redirected_to(clients_path)
  end

  def test_store_cookie_change_invalidates_the_session_without_the_switch_action
    other_store = register_store("Store 2")
    login(register_customer)
    cookies[:current_store_id] = other_store
    get(new_client_order_path)
    assert_redirected_to(clients_path)
    cookies[:current_store_id] = @store_id
    get(clients_path)
    assert_select("button", "Login")
  end

  def test_entering_a_password_without_an_account_does_not_log_in
    post(login_path, params: { client_id: register_customer, password: SecureRandom.hex(16) })
    assert_redirected_to(clients_path)
    follow_redirect!
    assert_select("#alert", "Incorrect password")
  end

  def test_login
    password = "1234qwer"
    customer_id = register_customer("Arkency")
    set_password(customer_id, password)

    post "/login", params: { client_id: customer_id, password: password }
    follow_redirect!

    assert_select("h1", "Arkency")
  end

  def test_login_with_incorrect_password
    password = "1234qwer"
    customer_id = register_customer("Arkency")
    set_password(customer_id, password)

    post "/login",
         params: {
           client_id: customer_id,
           password: "Wrong password"
         }
    follow_redirect!

    assert_equal("/clients", path)
  end

  def test_login_cannot_select_multiple_clients
    post(login_path, params: { client_id: [register_customer("First"), register_customer("Second")] })
    assert_response(:bad_request)
  end

  def test_forged_cookie_does_not_grant_access
    customer_id = register_customer("Victim")

    cookies["client_id"] = customer_id

    get "/client_orders"

    assert_redirected_to(clients_path)
  end

  def test_unknown_customer_cannot_log_in
    post "/login", params: { client_id: "not-existing-customer" }
    assert_response(:not_found)
    get(client_orders_path)
    assert_redirected_to(clients_path)
  end

  private

  def set_password(customer_id, password)
    post(customer_account_path(customer_id), params: { login: "customer@example.com", password: password })
    assert_redirected_to(customers_path)
  end
end
