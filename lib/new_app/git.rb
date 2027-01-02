# frozen_string_literal: true

require 'open3'

module NewApp
  # Runs a read-only git command in the repo; returns [output, success].
  class Git
    def initialize(root:)
      @root = root
    end

    def call(*args)
      output, status = Open3.capture2e('git', *args, chdir: root)
      [ output, status.success? ]
    end

    private

    attr_reader :root
  end
end
