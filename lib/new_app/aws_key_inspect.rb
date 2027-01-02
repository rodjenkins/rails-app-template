# frozen_string_literal: true

require 'open3'
require 'tmpdir'

module NewApp
  AwsKeyInfo = Data.define(:fingerprint, :expires_at, :revoked)

  # Reads one armored key with gpg in a throwaway GNUPGHOME, so no keyring
  # of the operator's is read or changed.
  class AwsKeyInspect
    def call(armored)
      Dir.mktmpdir('new_app_gnupg') do |home|
        File.chmod(0o700, home)
        key_file = File.join(home, 'key.asc')
        File.write(key_file, armored)
        parse(show_keys(home, key_file))
      end
    end

    private

    def show_keys(home, key_file)
      output, status = Open3.capture2e('gpg', '--homedir', home, '--batch', '--with-colons', '--show-keys', key_file)
      raise KeyCheckFailed, "gpg could not read the key: #{output.strip}" unless status.success?

      output
    end

    def parse(listing)
      records = listing.lines.map { |line| line.split(':') }
      keys = records.select { |fields| fields[0] == 'pub' }
      raise KeyCheckFailed, "Expected one key in the block, found #{keys.size}." unless keys.size == 1

      pub = keys.first
      fingerprint = records.find { |fields| fields[0] == 'fpr' }&.at(9)
      AwsKeyInfo.new(fingerprint:, expires_at: pub[6].to_s.empty? ? nil : Time.at(pub[6].to_i), revoked: pub[1] == 'r')
    end
  end
end
