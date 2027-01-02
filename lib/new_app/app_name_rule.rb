# frozen_string_literal: true

module NewApp
  # Returns why an app name is not usable, or nil.
  class AppNameRule
    FORMAT = /\A[a-z][a-z0-9_]{1,30}\z/
    RESERVED = %w[rails_app rails_app_template].freeze

    def initialize(taken_constant:)
      @taken_constant = taken_constant
    end

    def call(value)
      return 'App name must be snake_case: 2-31 lowercase letters, digits or underscores, starting with a letter.' unless value.match?(FORMAT)
      return 'App name: no trailing underscore and no repeated underscores.' if value.end_with?('_') || value.include?('__')
      return "#{value} is reserved for the template." if RESERVED.include?(value)

      camel = Names.new(snake: value).camel
      "#{camel} is already a Ruby or Rails constant; pick another name." if taken_constant.call(camel)
    end

    private

    attr_reader :taken_constant
  end
end
