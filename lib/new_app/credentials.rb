# frozen_string_literal: true

require 'active_support'
require 'active_support/encrypted_configuration'
require 'securerandom'
require 'tmpdir'

module NewApp
  # A fresh master key and encrypted credentials holding a fresh
  # secret_key_base, in Rails' own format, without opening an editor. Built
  # in a temporary folder and checked to decrypt before they are returned.
  class Credentials
    FILES = %w[config/master.key config/credentials.yml.enc].freeze
    # An env var nobody sets, so a RAILS_MASTER_KEY in the operator's shell
    # can't replace the new key.
    UNUSED_ENV_KEY = 'NEW_APP_UNUSED_MASTER_KEY'

    def call
      Dir.mktmpdir('new_app_credentials') do |dir|
        key = ActiveSupport::EncryptedFile.generate_key
        File.write(File.join(dir, 'master.key'), key)
        secret_key_base = SecureRandom.hex(64)
        configuration(dir).write("secret_key_base: #{secret_key_base}\n")
        raise WriteFailed, 'The new credentials did not decrypt with the new key.' unless configuration(dir).secret_key_base == secret_key_base

        [ Create.new(path: FILES[0], content: key, mode: 0o600), Create.new(path: FILES[1], content: File.read(File.join(dir, 'credentials.yml.enc')), mode: 0o644) ]
      end
    end

    private

    def configuration(dir)
      ActiveSupport::EncryptedConfiguration.new(
        config_path: File.join(dir, 'credentials.yml.enc'), key_path: File.join(dir, 'master.key'),
        env_key: UNUSED_ENV_KEY, raise_if_missing_key: true
      )
    end
  end
end
