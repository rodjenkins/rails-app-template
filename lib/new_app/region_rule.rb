# frozen_string_literal: true

module NewApp
  class RegionRule
    FORMAT = /\A[a-z]{2}(-[a-z]+)+-[0-9]{1,2}\z/

    def call(value)
      'Region must look like us-east-2 or eu-central-1.' unless value.match?(FORMAT)
    end
  end
end
