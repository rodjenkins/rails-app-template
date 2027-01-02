# frozen_string_literal: true

module NewApp
  # Same rule as the domain variable in infra/terraform/modules/app.
  class DomainRule
    FORMAT = /\A([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}\z/

    def call(value)
      'Domain must be a lowercase hostname such as example.com, with no scheme, path or port.' unless value.match?(FORMAT)
    end
  end
end
