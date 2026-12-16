require "test_helper"

class CustomerErasureTest < RealRESTestCase
  def setup
    run_command(Stores::RegisterStore.new(store_id))
    register_customer(customer_id, "Jane Doe")
    register_customer(other_customer_id, "John Doe")
    run_command(Authentication::RegisterAccount.new(account_id))
    run_command(Authentication::ConnectAccountToClient.new(account_id, customer_id))
    run_command(Authentication::SetLogin.new(account_id, "jane@example.com"))
    run_command(Authentication::SetPasswordHash.new(account_id, Digest::SHA256.hexdigest("secret123")))
  end

  def test_scavenger_deletes_events_of_the_erased_customer_for_good
    personal_events = events_in_owning_streams
    run_command(Crm::EraseCustomer.new(customer_id))

    scavenge

    personal_events.each do |event|
      assert_raises(RubyEventStore::EventNotFound) { event_store.read.event!(event.event_id) }
    end
    assert_equal([other_customer_id], registered_customer_ids & [customer_id, other_customer_id])
    assert_equal(["John Doe"], event_store.read.stream("Crm::Customer$#{other_customer_id}").map { |event| event.data.fetch(:name) })
    assert_equal(2, event_store.restore_stream("Crm::Customer$#{customer_id}").missing)
  end

  def test_erasure_can_be_undone_before_the_scavenger_runs
    run_command(Crm::EraseCustomer.new(customer_id))

    restore = event_store.restore_stream("Crm::Customer$#{customer_id}")

    assert_equal([0, 2], [restore.missing, restore.restored])
    assert_equal([Crm::CustomerRegistered, Crm::CustomerErased], event_store.read.stream("Crm::Customer$#{customer_id}").map(&:class))
  end

  private

  def store_id
    @store_id ||= SecureRandom.uuid
  end

  def customer_id
    @customer_id ||= SecureRandom.uuid
  end

  def other_customer_id
    @other_customer_id ||= SecureRandom.uuid
  end

  def account_id
    @account_id ||= SecureRandom.uuid
  end

  def register_customer(id, name)
    run_command(Crm::RegisterCustomer.new(id, name))
    run_command(Stores::RegisterCustomer.new(store_id, id))
  end

  def events_in_owning_streams
    [
      "Crm::Customer$#{customer_id}",
      "Authentication::Account$#{account_id}",
      "CustomerErasure$#{customer_id}"
    ].flat_map { |stream| event_store.read.stream(stream).to_a }
  end

  def registered_customer_ids
    event_store.read.stream("$by_type_Crm::CustomerRegistered").map { |event| event.data.fetch(:customer_id) }
  end
end
