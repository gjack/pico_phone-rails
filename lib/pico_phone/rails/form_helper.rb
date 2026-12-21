# frozen_string_literal: true

module PicoPhone
  module Rails
    # Computes what a phone field should display, the same way live validation
    # reformats it on blur: national format for a valid number of the field's
    # region, international format for a valid number of any other region (so a
    # foreign number keeps its country code instead of passing for a local one),
    # and the raw string otherwise -- so a user re-editing an invalid or partial
    # number sees exactly what they typed, not a blank or garbled reformat.
    #
    # The field's region is +region+, or +PicoPhone.default_country+ when that's
    # set. With neither, every valid number displays internationally: national
    # digits couldn't be read back on submit without a region. Shared by
    # {FormHelper} and {FormBuilderExtension}.
    #
    # @param value [String, PicoPhone::PhoneNumber, nil]
    # @param region [String, nil] ISO 3166-1 alpha-2 region of the field: used to read +value+ when it's a
    #   raw string, and to decide between national and international format
    # @return [String, nil]
    def self.phone_field_display_value(value, region)
      return nil if value.nil?

      if value.is_a?(PicoPhone::PhoneNumber)
        phone_number = value
      else
        string = value.to_s
        return string if string.empty?

        phone_number = PicoPhone.parse(string, region)
      end
      return phone_number.to_s unless phone_number.valid?

      field_format(phone_number, region || default_region)
    end

    # @param phone_number [PicoPhone::PhoneNumber] a valid number
    # @param field_region [String, nil]
    # @return [String] national format for a number of +field_region+, international otherwise
    def self.field_format(phone_number, field_region)
      return phone_number.national if field_region && phone_number.valid_for_country?(field_region)

      phone_number.international
    end
    private_class_method :field_format

    # @param region [String, nil]
    # @param validate_path [String] the mounted engine's validate endpoint
    # @param strict [Boolean] whether a number valid for a different country than +region+
    #   still counts as invalid (matching a validator that enforces +region:+) or clears
    #   the error (matching a validator that accepts any valid number)
    # @return [Hash] Stimulus data attributes for +live:+ validation
    def self.live_validation_data(region, validate_path, strict: true)
      {
        controller: "phone",
        action: "input->phone#validate blur->phone#reformat",
        phone_region_value: region.to_s,
        phone_strict_value: strict,
        phone_url_value: validate_path
      }
    end

    # Included into ActionView::Base by the railtie once ActionView loads.
    # Adds +pico_phone_field_tag+, a +text_field_tag+-like helper that
    # displays national format for a valid number while leaving the
    # underlying +<input>+ free to submit whatever string the user types.
    #
    # Named distinctly from Rails' own +phone_field_tag+/+f.phone_field+
    # (a built-in alias for +telephone_field+, plain +<input type="tel">+
    # with no formatting) rather than overriding it -- redefining a core
    # Rails helper would silently change behavior for every +phone_field+
    # call in an app, not just ones backed by a PicoPhone-managed attribute.
    #
    # @example
    #   pico_phone_field_tag :phone, @contact.phone, region: "US"
    module FormHelper
      # @param name [String, Symbol]
      # @param value [String, PicoPhone::PhoneNumber, nil]
      # @param region [String, nil] ISO 3166-1 alpha-2 region of the field (see
      #   {PicoPhone::Rails.phone_field_display_value}); defaults to +PicoPhone.default_country+
      # @param live [Boolean] wire up debounced validation/reformatting; requires the engine to be mounted
      # @param strict [Boolean] see {PicoPhone::Rails.live_validation_data}; only relevant when +live:+ is true
      # @return [String] an HTML-safe +<input type="tel">+ tag
      def pico_phone_field_tag(name, value = nil, region: nil, live: false, strict: true, **options)
        display_value = PicoPhone::Rails.phone_field_display_value(value, region)
        if live
          data = PicoPhone::Rails.live_validation_data(region, pico_phone_rails.validate_path, strict: strict)
          options[:data] = data.merge(options[:data] || {})
        end
        text_field_tag(name, display_value, options.merge(type: "tel"))
      end
    end

    # Included into ActionView::Helpers::FormBuilder by the railtie once
    # ActionView loads. Adds +f.pico_phone_field+, mirroring
    # {FormHelper#pico_phone_field_tag} but bound to the form's object.
    #
    # @example
    #   f.pico_phone_field :phone, region: "US"
    #   f.pico_phone_field :phone, region: ->(contact) { contact.organization.region }
    module FormBuilderExtension
      # @param method [Symbol] the attribute to render
      # @param region [String, Symbol, Proc, nil] ISO 3166-1 alpha-2 region of the field (see
      #   {PicoPhone::Rails.phone_field_display_value}) -- a String is used as-is, a Symbol is called as an
      #   instance method on the form's object, a Proc is called with the object, same resolution rules as
      #   {Extraction.extract_phone_numbers_from} and {PhoneSearchIndex.maintain_phone_search_index}. Defaults
      #   to the +region:+ of the attribute's +:phone_number+ type, then +PicoPhone.default_country+
      # @param live [Boolean] wire up debounced validation/reformatting; requires the engine to be mounted
      # @param strict [Boolean] see {PicoPhone::Rails.live_validation_data}; only relevant when +live:+ is true
      # @return [String] an HTML-safe +<input type="tel">+ tag
      def pico_phone_field(method, region: nil, live: false, strict: true, **options)
        resolved_region = PicoPhone::Rails.resolve_region(region, object) ||
                          PicoPhone::Rails.attribute_type_region(object, method)
        display_value = PicoPhone::Rails.phone_field_display_value(object.public_send(method), resolved_region)
        if live
          validate_path = @template.pico_phone_rails.validate_path
          data = PicoPhone::Rails.live_validation_data(resolved_region, validate_path, strict: strict)
          options[:data] = data.merge(options[:data] || {})
        end
        text_field(method, options.merge(value: display_value, type: "tel"))
      end
    end
  end
end
