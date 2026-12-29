require_relative "../test_helper"

class ClientInboxTest < InMemoryRESIntegrationTestCase

  def test_customer_sees_inbox_messages
    register_store("Test Store")
    customer_id = register_customer
    login(customer_id)
    get "/client/inbox"
    assert_response :success
    assert_select "h1", "Your Inbox"
    assert_message_unread("Welcome to our platform!", /minute ago/)
    post "/client/inbox/mark_as_read", params: { message_id: inbox_message_id }
    follow_redirect!
    assert_message_read("Welcome to our platform!", /minute ago/)
  end

  def test_customer_deletes_own_account
    register_store("Test Store")
    customer_id = register_customer("Jane Doe")
    other_customer_id = register_customer("John Doe")
    login(customer_id)

    post "/client/erase_account"
    follow_redirect!

    assert_select("#notice", "Your account was deleted")
    assert_select("option", text: "Jane Doe", count: 0)
    assert_select("option", "John Doe")
    get "/client/inbox"
    assert_redirected_to(clients_path)
    login(other_customer_id)
    get "/client/inbox"
    assert_message_unread("Welcome to our platform!", /minute ago/)
  end

  def test_switching_stores_protects_the_inbox_and_unread_status
    first_store = register_store("First")
    owner = register_customer("Owner")
    login(owner)
    get(client_inbox_path)
    assert_includes(response.headers.fetch("Cache-Control"), "no-store")
    assert_select("meta[name='turbo-cache-control'][content='no-cache']")
    message_id = inbox_message_id

    post(switch_store_path, params: { store_id: register_store("Second") })
    get(client_inbox_path)
    assert_redirected_to(clients_path)
    post(client_inbox_mark_as_read_path, params: { message_id: message_id })
    assert_redirected_to(clients_path)

    login(register_customer("Other"))
    get(client_inbox_path)
    refute_equal(message_id, inbox_message_id)
    post(client_inbox_mark_as_read_path, params: { message_id: message_id })
    assert_response(:not_found)

    post(switch_store_path, params: { store_id: first_store })
    login(owner)
    get(client_inbox_path)
    assert_equal(message_id, inbox_message_id)
    assert_message_unread("Welcome to our platform!", /minute ago/)
  end

  def test_another_customer_cant_mark_my_message_as_read_even_when_know_the_id
    register_store("Test Store")
    another_customer_id = register_customer("Another Customer")
    customer_id = register_customer
    login(customer_id)
    get(client_inbox_path)
    other_client_message_id = inbox_message_id
    login(another_customer_id)
    get "/client/inbox"

    assert_response :success
    assert_select "h1", "Your Inbox"
    assert_message_unread("Welcome to our platform!", /minute ago/)
    refute_equal(other_client_message_id, inbox_message_id)

    post "/client/inbox/mark_as_read",
         params: { message_id: other_client_message_id }
    assert_response :missing
  end

  private

  def inbox_message_id
    css_select("input[name='message_id']").sole["value"]
  end

  def assert_message_unread(title, timestamp)
    assert_select "h3.font-bold.text-gray-900.text-lg.cursor-pointer", 1
    assert_select "h3.font-bold.text-gray-900.text-lg", title
    assert_select "span.text-sm.text-gray-500", timestamp
    assert_select "span.inline-block.h-2.w-2.rounded-full.bg-blue-600"
  end

  def assert_message_read(title, timestamp)
    assert_select "h3.font-bold", false
    assert_select "h3.text-gray-700.text-lg", 1
    assert_select "h3.text-gray-700.text-lg", title
    assert_select "span.text-sm.text-gray-500", timestamp
    assert_select "span.inline-block.h-2.w-2.rounded-full.bg-blue-600", 0
  end

end
