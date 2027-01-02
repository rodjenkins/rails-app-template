# frozen_string_literal: true

module NewApp
  # Returns AWS's current copy of the pinned AWS CLI key, ready to replace
  # .devcontainer/awscli-public-key.asc, or fails. The pinned fingerprint in
  # .devcontainer/Dockerfile is never changed here: a new key needs a
  # reviewed commit, or the signature check would mean nothing.
  class AwsKeyVerify
    DOCKERFILE = '.devcontainer/Dockerfile'
    KEY_FILE = '.devcontainer/awscli-public-key.asc'
    PIN = /^ARG AWSCLI_PGP_FINGERPRINT=(\h{40})$/

    def initialize(root:, page:, now: Time.now, inspect_key: AwsKeyInspect.new)
      @root = root
      @page = page
      @now = now
      @inspect_key = inspect_key
    end

    def call
      committed = inspect_key.call(read(KEY_FILE))
      candidates = AwsKeyBlocks.new.call(page.call).map { |armored| [ armored, inspect_key.call(armored) ] }
      candidates.each { |_armored, info| check(info, committed) }
      candidates.max_by { |_armored, info| expiry(info) }.first
    end

    private

    attr_reader :root, :page, :now, :inspect_key

    def check(info, committed)
      fail_with("The key in #{page} (#{info.fingerprint}) does not match the pinned fingerprint #{pinned} in #{DOCKERFILE}.") unless info.fingerprint == pinned
      fail_with("The key in #{page} is revoked.") if info.revoked
      fail_with("The key in #{page} has expired (#{info.expires_at}).") if info.expires_at && info.expires_at <= now
      fail_with("The key in #{page} expires earlier than the committed key (#{info.expires_at} < #{committed.expires_at}).") if expiry(info) < expiry(committed)
    end

    # A key without an expiry sorts after every dated one.
    def expiry(info)
      info.expires_at ? info.expires_at.to_i : Float::INFINITY
    end

    def pinned
      @pinned ||= read(DOCKERFILE)[PIN, 1] || fail_with("No ARG AWSCLI_PGP_FINGERPRINT in #{DOCKERFILE}.")
    end

    def read(file)
      File.read(File.join(root, file))
    rescue SystemCallError => e
      fail_with("Could not read #{file}: #{e.message}")
    end

    def fail_with(message)
      raise KeyCheckFailed, message
    end
  end
end
