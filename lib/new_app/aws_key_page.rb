# frozen_string_literal: true

require 'net/http'
require 'openssl'
require 'uri'

module NewApp
  # Reads AWS's install guide, which embeds the AWS CLI public key; AWS
  # publishes no separate key file. The location may also be a local file
  # (specs use one). Either way the key must match the pinned fingerprint.
  class AwsKeyPage
    URL = 'https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.md'
    TIMEOUT_SECONDS = 20

    def initialize(location: URL)
      @location = location
    end

    def call
      location.start_with?('https://') ? download : File.read(location)
    rescue SystemCallError, IOError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError => e
      raise KeyCheckFailed, "Could not read #{location}: #{e.message}"
    end

    def to_s = location

    private

    attr_reader :location

    # Redirects are not followed: the guide is fetched from AWS only.
    def download
      uri = URI(location)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT_SECONDS, read_timeout: TIMEOUT_SECONDS) do |http|
        http.get(uri.request_uri)
      end
      raise KeyCheckFailed, "Could not read #{location}: HTTP #{response.code}" unless response.is_a?(Net::HTTPOK)

      response.body
    end
  end
end
