# frozen_string_literal: true

module NewApp
  # make new_app: asks, shows every change, and writes only on an explicit
  # yes. Never commits, pushes, runs Docker or calls an AWS account; the
  # only network call is the read-only download of AWS's install guide.
  # Returns the exit status.
  class Command
    def initialize(root:, input:, output:, env:)
      @root = root
      @input = input
      @output = output
      @env = env
    end

    def call
      Preflight.new(root:, git:).call
      answers = Questionnaire.new(prompt: Prompt.new(input:, output:), taken_constant: TakenConstant.new(root:), current_profile: env['AWS_PROFILE']).call
      output.puts "Checking the AWS CLI signing key in #{page}..."
      aws_key = AwsKeyVerify.new(root:, page:).call
      output.puts 'The AWS CLI signing key matches the pinned fingerprint.'
      operations = plan.call(answers, aws_key)
      Review.new(output:, ignored:).call(answers, operations, Credentials::FILES)
      return declined unless approved?

      raise Refused, 'A reviewed file changed after the review. Run make new_app again.' unless plan.call(answers, aws_key) == operations

      written = operations.dup.insert(-2, *Credentials.new.call)
      Apply.new(root:).call(written)
      output.puts NextSteps.new(answers:, operations: written, ignored:).call
      0
    rescue Refused, Aborted, KeyCheckFailed, MissingToken => e
      stop(e.message)
    rescue WriteFailed => e
      stop("Write failed: #{e.message}", nothing_written: false)
    rescue Interrupt
      stop("\nAborted.", status: 130)
    end

    private

    attr_reader :root, :input, :output, :env

    def approved?
      output.print 'Apply these changes? [y/N] '
      %w[y yes].include?(input.gets.to_s.strip.downcase)
    end

    def declined
      stop('Declined.')
    end

    def stop(message, status: 1, nothing_written: true)
      output.puts message
      output.puts 'Nothing was written.' if nothing_written
      status
    end

    def plan
      @plan ||= Plan.new(root:, git:)
    end

    def page
      @page ||= AwsKeyPage.new(location: env.fetch('NEW_APP_AWS_KEY_PAGE', AwsKeyPage::URL))
    end

    def ignored
      @ignored ||= ->(path) { git.call('check-ignore', '-q', '--', path)[1] }
    end

    def git
      @git ||= Git.new(root:)
    end
  end
end
