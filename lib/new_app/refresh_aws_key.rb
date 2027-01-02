# frozen_string_literal: true

module NewApp
  # make refresh_aws_key: replaces the committed AWS CLI key with AWS's
  # current copy of the same pinned key, for when it nears its expiry.
  # Returns the exit status.
  class RefreshAwsKey
    def initialize(root:, output:, page:)
      @root = root
      @output = output
      @page = page
    end

    def call
      key = AwsKeyVerify.new(root:, page:).call
      path = File.join(root, AwsKeyVerify::KEY_FILE)
      return report("#{AwsKeyVerify::KEY_FILE} is already AWS's current copy of the pinned key.") if File.read(path) == key

      File.write(path, key)
      report("Replaced #{AwsKeyVerify::KEY_FILE} with AWS's current copy of the pinned key. Commit it and rebuild the dev container.")
    rescue KeyCheckFailed => e
      output.puts e.message, 'Nothing was written.'
      1
    end

    private

    attr_reader :root, :output, :page

    def report(message)
      output.puts message
      0
    end
  end
end
