# frozen_string_literal: true

module NewApp
  # Same rule as make's check_env. The combined limit keeps
  # <app_name>-<env>-backups-<account id> within S3's 63 characters.
  class EnvironmentRule
    FORMAT = /\A[a-z0-9][a-z0-9-]{0,14}[a-z0-9]\z/
    COMBINED_MAX = 41

    def initialize(app_name_length:)
      @app_name_length = app_name_length
    end

    def call(value)
      return 'Environment must be 2-16 lowercase letters, digits or hyphens, starting and ending with a letter or digit.' unless value.match?(FORMAT)

      longest = COMBINED_MAX - app_name_length
      "App name and environment together must be at most #{COMBINED_MAX} characters; use an environment of at most #{longest}." if value.length > longest
    end

    private

    attr_reader :app_name_length
  end
end
