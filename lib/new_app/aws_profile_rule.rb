# frozen_string_literal: true

module NewApp
  # Keeps the profile safe to print in shell commands. The Makefile applies
  # the same character rule when it reads config/new_app.local.yml.
  class AwsProfileRule
    FORMAT = /\A[A-Za-z0-9_.@-]+\z/

    def call(value)
      'AWS profile may contain only letters, digits, _, -, . and @.' unless value.match?(FORMAT)
    end
  end
end
