# frozen_string_literal: true

module NewApp
  # Collects the answers, in the order the operator is asked.
  class Questionnaire
    DEFAULT_REGION = 'us-east-2'
    DEFAULT_ENVIRONMENT = 'production'

    def initialize(prompt:, taken_constant:, current_profile:)
      @prompt = prompt
      @taken_constant = taken_constant
      @current_profile = current_profile
    end

    def call
      snake = prompt.call('App name (snake_case)', rule: AppNameRule.new(taken_constant:))
      Answers.new(
        names: Names.new(snake:),
        domain: prompt.call('Domain', rule: DomainRule.new),
        aws_profile: prompt.call('AWS profile', rule: AwsProfileRule.new, default: profile_default),
        region: prompt.call('Region', rule: RegionRule.new, default: DEFAULT_REGION),
        environment: prompt.call('Environment', rule: EnvironmentRule.new(app_name_length: snake.length), default: DEFAULT_ENVIRONMENT)
      )
    end

    private

    attr_reader :prompt, :taken_constant, :current_profile

    def profile_default
      current_profile if current_profile && AwsProfileRule.new.call(current_profile).nil?
    end
  end
end
