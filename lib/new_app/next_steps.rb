# frozen_string_literal: true

module NewApp
  # What to commit, what to keep local, and the make targets to run next.
  class NextSteps
    def initialize(answers:, operations:, ignored:)
      @answers = answers
      @operations = operations
      @ignored = ignored
    end

    def call
      local, committed = written.partition { |path| ignored.call(path) }
      [
        '', 'Done. make new_app never commits; commit these files (git add -A):', *committed.map { |path| "  #{path}" },
        *renamed_from.map { |path| "  #{path} (deleted, renamed)" },
        '', 'Keep these local; they are gitignored. Back them up along with config/master.key:', *local.map { |path| "  #{path}" },
        '', "The dev container's Claude Code volume is now #{answers.names.kebab}-claude-config: log in to Claude Code again after the rebuild.",
        '', 'Next steps', *commands, ''
      ].join("\n")
    end

    private

    attr_reader :answers, :operations, :ignored

    def written
      operations.map { |operation| operation.is_a?(Rename) ? operation.to : operation.path }
    end

    def renamed_from
      operations.grep(Rename).map(&:from)
    end

    def commands
      env = answers.environment
      [
        "  # Fill in ssh_public_key and dns_profile in infra/terraform/envs/#{env}/env.tfvars,",
        '  # back up config/master.key, and rebuild the dev container.',
        '  make aws_login',
        '  make bootstrap_plan && make bootstrap_apply',
        "  make plan ENV=#{env} && make apply ENV=#{env}",
        '  # Set the three secret values in Secrets Manager (README, Secrets).',
        "  make dns ENV=#{env}      # prints the Route 53 commands; Rod runs them by hand",
        "  make setup ENV=#{env}",
        '  # Later deploys:',
        "  make deploy ENV=#{env}"
      ]
    end
  end
end
