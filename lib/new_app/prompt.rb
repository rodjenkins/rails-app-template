# frozen_string_literal: true

module NewApp
  # Asks one question until the rule accepts the answer.
  class Prompt
    def initialize(input:, output:)
      @input = input
      @output = output
    end

    def call(label, rule:, default: nil)
      loop do
        output.print(default ? "#{label} [#{default}]: " : "#{label}: ")
        answer = input.gets or raise Aborted, 'No answer (end of input).'
        value = answer.strip.empty? && default ? default : answer.strip
        error = rule.call(value)
        return value unless error

        output.puts(error)
      end
    end

    private

    attr_reader :input, :output
  end
end
