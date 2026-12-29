require "rails_event_store"
require "arkency/command_bus"

require_relative "../../lib/configuration"

Rails.configuration.to_prepare do
  require "active_record/base"

  Rails.configuration.event_store = Infra::EventStore.main(
    repository: RubyEventStore::StreamMetadataAwareRepository.new(
      RubyEventStore::ActiveRecord::EventRepository.new(serializer: JSON)
    )
  )
  Rails.configuration.command_bus = Arkency::CommandBus.new

  Configuration.new.call(Rails.configuration.event_store, Rails.configuration.command_bus)
end
