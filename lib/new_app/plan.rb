# frozen_string_literal: true

module NewApp
  # Every file change for the answers, in the order they are written, with
  # the marker last. Reads only; builds the same list again after approval
  # so a file changed in between is caught.
  class Plan
    def initialize(root:, git:)
      @root = root
      @git = git
    end

    def call(answers, aws_key)
      edits = TemplateEdits.new(root:, names: answers.names).call
      renamed = edits.to_h { |edit| [ edit.is_a?(Rename) ? edit.from : edit.path, edit.after ] }
      operations = edits + EnvironmentFiles.new(root:, answers:, renamed:, git:).call + [ readme(answers), *key_change(aws_key), marker(answers) ]
      operations.each { |operation| refuse_existing(operation) }
    end

    private

    attr_reader :root, :git

    def readme(answers)
      before = read('README.md')
      Edit.new(path: 'README.md', before:, after: ReadmeRewrite.new(answers:).call(before))
    end

    def key_change(aws_key)
      before = read(AwsKeyVerify::KEY_FILE)
      before == aws_key ? [] : [ Edit.new(path: AwsKeyVerify::KEY_FILE, before:, after: aws_key) ]
    end

    # Committed in the app; no secrets, domain or profile.
    def marker(answers)
      Create.new(path: MARKER, content: "app_name: #{answers.names.snake}\nenvironment: #{answers.environment}\n", mode: 0o644)
    end

    def refuse_existing(operation)
      destination = operation.is_a?(Rename) ? operation.to : operation.path
      return if operation.is_a?(Edit) || !File.exist?(File.join(root, destination))

      raise Refused, "#{destination} already exists; make new_app never overwrites it."
    end

    def read(file)
      File.read(File.join(root, file))
    end
  end
end
