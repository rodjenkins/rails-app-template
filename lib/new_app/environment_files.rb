# frozen_string_literal: true

module NewApp
  # The chosen environment's files, built from the already renamed
  # templates: the Terraform folder, the Kamal file, both filled tfvars and
  # the saved AWS profile. Domain, region and profile land only in
  # gitignored files.
  class EnvironmentFiles
    TEMPLATE_DIR = 'infra/terraform/envs/_template'
    DOMAIN_LINE = 'domain = "example.com"'
    REGION_LINE = 'aws_region = "us-east-2"'

    def initialize(root:, answers:, renamed:, git:)
      @root = root
      @answers = answers
      @renamed = renamed
      @git = git
    end

    def call
      terraform_folder + [
        create("config/deploy.#{env}.yml", content('config/deploy.example.yml')),
        create("#{env_dir}/env.tfvars", fill("#{TEMPLATE_DIR}/env.tfvars.example", DOMAIN_LINE => %(domain = "#{answers.domain}"), REGION_LINE => region_line)),
        create('infra/terraform/bootstrap/bootstrap.tfvars', fill('infra/terraform/bootstrap/bootstrap.tfvars.example', REGION_LINE => region_line)),
        create('config/new_app.local.yml', "aws_profile: #{answers.aws_profile}\n")
      ]
    end

    private

    attr_reader :root, :answers, :renamed, :git

    # Tracked files only: never .terraform/, state or plan files.
    def terraform_folder
      output, ok = git.call('ls-files', '-z', '--', TEMPLATE_DIR)
      raise Refused, "git ls-files #{TEMPLATE_DIR} failed." unless ok

      output.split("\0").map do |file|
        create(file.sub(TEMPLATE_DIR, env_dir), content(file), File.stat(File.join(root, file)).mode & 0o777)
      end
    end

    def fill(file, lines)
      lines.reduce(content(file)) do |text, (line, replacement)|
        raise MissingToken, "#{file} no longer contains #{line.inspect}." unless text.include?(line)

        text.sub(line) { replacement }
      end
    end

    def content(file)
      renamed.fetch(file) { File.read(File.join(root, file)) }
    end

    def create(path, text, mode = 0o644)
      Create.new(path:, content: text, mode:)
    end

    def region_line = %(aws_region = "#{answers.region}")

    def env = answers.environment

    def env_dir = "infra/terraform/envs/#{env}"
  end
end
