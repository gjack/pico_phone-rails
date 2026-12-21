# frozen_string_literal: true

require "action_controller"

module PicoPhone
  module Rails
    # `region:` always arrives as an already-resolved String -- no record lookup.
    class ValidationsController < ActionController::Base
      def validate
        phone = params[:phone].to_s
        return render json: { valid: false, blank: true } if phone.strip.empty?

        render json: response_for(phone, params[:region].presence)
      end

      private

      def response_for(phone, region)
        phone_number = PicoPhone.parse(phone, region)
        return any_region_response(phone_number) unless region
        return regional_payload(phone_number) if phone_number.valid_for_country?(region)

        # Valid for another region, when the input carries its own country code (a leading "+"
        # or a recognized IDD exit code, e.g. US's "011"). A bare national-style number with no
        # country code of its own (e.g. "020 7946 0958" typed into a region: "US" field) stays
        # invalid: it was read as a number of `region`, and there's no signal pointing at any
        # other specific country.
        return invalid_payload if phone_number.valid_countries.empty?

        cross_country_payload(phone_number)
      end

      # No region: like a PhoneValidator without region:, any valid number is valid, and
      # strict: doesn't apply. PicoPhone.default_country, when set, only decides the format.
      def any_region_response(phone_number)
        return invalid_payload unless phone_number.valid?

        default_region = PicoPhone::Rails.default_region
        return regional_payload(phone_number) if default_region && phone_number.valid_for_country?(default_region)

        { valid: true, blank: false, e164: phone_number.e164, international: phone_number.international }
      end

      def regional_payload(phone_number)
        { valid: true, blank: false, e164: phone_number.e164, national: phone_number.national }
      end

      def cross_country_payload(phone_number)
        strict = params.fetch(:strict, true)
        payload = {
          valid: !strict,
          blank: false,
          e164: phone_number.e164,
          international: phone_number.international
        }
        payload[:message] = invalid_message if strict
        payload
      end

      def invalid_payload
        { valid: false, blank: false, message: invalid_message }
      end

      def invalid_message
        I18n.t("errors.messages.invalid_phone")
      end
    end
  end
end
