module Crm
  class CustomerErased < Infra::Event
    attribute :customer_id, Infra::Types::UUID
  end
end
