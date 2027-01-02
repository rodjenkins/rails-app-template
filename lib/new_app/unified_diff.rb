# frozen_string_literal: true

require 'open3'
require 'tmpdir'

module NewApp
  # diff -u of two texts, labelled like git (a/..., b/..., /dev/null).
  class UnifiedDiff
    def call(from:, to:, before:, after:)
      Dir.mktmpdir('new_app_diff') do |dir|
        old_file = write(dir, 'old', before)
        new_file = write(dir, 'new', after)
        output, status = Open3.capture2('diff', '-u', '--label', from, '--label', to, old_file, new_file)
        raise Refused, "diff failed for #{to}." if status.exitstatus > 1

        output
      end
    end

    private

    def write(dir, name, text)
      File.join(dir, name).tap { |path| File.write(path, text.to_s) }
    end
  end
end
