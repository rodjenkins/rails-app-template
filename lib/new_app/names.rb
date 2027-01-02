# frozen_string_literal: true

module NewApp
  # The app name in every form the template uses, derived from snake_case.
  # kebab-case goes to Kamal, ECR, S3, Secrets Manager and Terraform, which
  # reject underscores.
  Names = Data.define(:snake) do
    def kebab = snake.tr('_', '-')

    def camel = parts.map(&:capitalize).join

    def display = parts.map(&:capitalize).join(' ')

    def tokens = { snake:, kebab:, camel:, display: }

    private

    def parts = snake.split('_')
  end
end
