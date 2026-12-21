# frozen_string_literal: true

module PicoPhone
  module Rails
    # Resolves a `region:` option that may be a plain region code, or --
    # for apps where the correct region varies per record (multi-tenant,
    # multi-region) -- a Symbol naming an instance method, or a Proc called
    # with the record. Shared by {Extraction} and {PhoneSearchIndex}.
    #
    # @param region [String, Symbol, Proc]
    # @param record [Object]
    # @return [String, nil]
    def self.resolve_region(region, record)
      case region
      when Symbol then record.public_send(region)
      when Proc then region.call(record)
      else region
      end
    end

    # The app-wide region set with +PicoPhone.default_country+, which pico_phone already uses to
    # read national-format input whenever no region is passed.
    #
    # @return [String, nil] +nil+ when it isn't set (pico_phone reports "ZZ", unknown region)
    def self.default_region
      region = PicoPhone.default_country
      region unless region.nil? || region == "ZZ"
    end

    # @param record [Object]
    # @param attribute [Symbol, String]
    # @return [String, nil] the +region:+ of +attribute+'s +:phone_number+ attribute type, if it has one
    def self.attribute_type_region(record, attribute)
      return unless record.class.respond_to?(:attribute_types)

      type = record.class.attribute_types[attribute.to_s]
      type.region if type.is_a?(PicoPhone::Rails::Type)
    end
  end
end
