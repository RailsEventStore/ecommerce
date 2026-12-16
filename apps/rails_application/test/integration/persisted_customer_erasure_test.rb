require "test_helper"

class PersistedCustomerErasureTest < RealRESIntegrationTestCase
  def setup
    post "/admin/stores", params: { store_id: SecureRandom.uuid, name: "Test Store" }
    @customer_id = register_customer("Jane Doe")
    @other_customer_id = register_customer("John Doe")
    post "/customers/#{@customer_id}/account", params: { login: "jane@example.com", password: "secret123" }
  end

  def test_scavenger_deletes_events_of_the_erased_customer_for_good
    personal_events = events_in_owning_streams
    post "/customers/#{@customer_id}/erasure"

    scavenge

    personal_events.each do |event|
      assert_raises(RubyEventStore::EventNotFound) { event_store.read.event!(event.event_id) }
    end
    assert_equal([@other_customer_id], registered_customer_ids & [@customer_id, @other_customer_id])
    assert_equal(["John Doe"], event_store.read.stream("Crm::Customer$#{@other_customer_id}").map { |event| event.data.fetch(:name) })
    assert_equal(2, event_store.restore_stream("Crm::Customer$#{@customer_id}").missing)
  end

  def test_erasure_can_be_undone_before_the_scavenger_runs
    post "/customers/#{@customer_id}/erasure"

    restore = event_store.restore_stream("Crm::Customer$#{@customer_id}")

    assert_equal([0, 2], [restore.missing, restore.restored])
    assert_equal([Crm::CustomerRegistered, Crm::CustomerErased], event_store.read.stream("Crm::Customer$#{@customer_id}").map(&:class))
  end

  private

  def event_store
    Rails.configuration.event_store
  end

  def register_customer(name)
    customer_id = SecureRandom.uuid
    post "/customers", params: { customer_id: customer_id, name: name }
    customer_id
  end

  def events_in_owning_streams
    [
      "Crm::Customer$#{@customer_id}",
      "Authentication::Account$#{account_id}",
      "CustomerErasure$#{@customer_id}"
    ].flat_map { |stream| event_store.read.stream(stream).to_a }
  end

  def account_id
    event_store.read.stream("CustomerErasure$#{@customer_id}").of_type(Authentication::AccountConnectedToClient).first.data.fetch(:account_id)
  end

  def registered_customer_ids
    event_store.read.stream("$by_type_Crm::CustomerRegistered").map { |event| event.data.fetch(:customer_id) }
  end

  def scavenge
    RubyEventStore::Scavenger::Runner.active_record(
      serializer: JSON,
      allow_in_process: true,
      grace_period: 0,
      force: true,
      policy: :purge,
      confirm: :i_understand_global_position_gaps
    ).call(dry_run: false)
  end
end
