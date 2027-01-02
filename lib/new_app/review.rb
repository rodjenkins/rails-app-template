# frozen_string_literal: true

module NewApp
  # Prints every value and every file change before anything is written.
  class Review
    def initialize(output:, ignored:, diff: UnifiedDiff.new)
      @output = output
      @ignored = ignored
      @diff = diff
    end

    def call(answers, operations, secret_files)
      output.puts '', 'Values', values(answers), '', 'File changes (nothing is written until you approve)', ''
      operations.each { |operation| output.print(change(operation)) }
      secret_files.each { |file| output.puts "New file: #{file} (gitignored, contents not shown), generated after approval" }
      output.puts ''
    end

    private

    attr_reader :output, :ignored, :diff

    def values(answers)
      names = answers.names
      [
        [ 'App name (snake_case)', names.snake ], [ 'kebab-case', names.kebab ], [ 'CamelCase', names.camel ],
        [ 'Display name', names.display ], [ 'Domain', answers.domain ], [ 'AWS profile', answers.aws_profile ],
        [ 'Region', answers.region ], [ 'Environment', answers.environment ]
      ].map { |label, value| format('  %-22<label>s %<value>s', label:, value:) }
    end

    def change(operation)
      case operation
      when Edit then diff.call(from: "a/#{operation.path}", to: "b/#{operation.path}", before: operation.before, after: operation.after)
      when Rename then diff.call(from: "a/#{operation.from}", to: "b/#{operation.to}", before: operation.before, after: operation.after)
      when Create then diff.call(from: '/dev/null', to: "b/#{operation.path}#{' (gitignored)' if ignored.call(operation.path)}", before: '', after: operation.content)
      end
    end
  end
end
