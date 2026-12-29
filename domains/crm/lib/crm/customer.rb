module Crm
  class Customer
    include AggregateRoot

    AlreadyVip = Class.new(StandardError)
    AlreadyRegistered = Class.new(StandardError)
    NotExists = Class.new(StandardError)
    AlreadyErased = Class.new(StandardError)

    def initialize(id)
      @id = id
    end

    def register(name)
      raise AlreadyRegistered if @registered
      apply CustomerRegistered.new(
          data: {
              customer_id: @id,
              name: name
          }
        )
    end

    def rename(name)
      apply CustomerRenamed.new(
          data: {
              customer_id: @id,
              name: name
          }
        )
    end

    def promote_to_vip
      raise AlreadyVip if @vip
      apply CustomerPromotedToVip.new(
          data: {
            customer_id: @id
          }
        )
    end

    def erase
      raise NotExists unless @registered
      raise AlreadyErased if @erased
      apply CustomerErased.new(
          data: {
            customer_id: @id
          }
        )
    end

    on CustomerRegistered do |event|
      @registered = true
    end

    on CustomerRenamed do |event|
    end

    on CustomerPromotedToVip do |event|
      @vip = true
    end

    on CustomerErased do |event|
      @erased = true
    end
  end
end
