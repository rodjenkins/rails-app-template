# frozen_string_literal: true

module NewApp
  # The explicit inventory of files that name the template (table A of
  # scriptmonkey/workflows#489), with the exact tokens to replace. No blind
  # replace across the repo. spec/integration/template_identifiers_spec.rb
  # fails when a file outside this list names the template.
  class TemplateEdits
    PG_BACKUP = [ 'rails-app-pg-backup', '%<kebab>s-pg-backup' ].freeze
    TFSTATE = [ 'rails-app-tfstate', '%<kebab>s-tfstate' ].freeze
    TOKENS = {
      '.devcontainer/devcontainer.json' => [ [ 'rails-app (Rails, Postgres', '%<kebab>s (Rails, Postgres' ], [ 'rails-app-claude-config', '%<kebab>s-claude-config' ] ],
      'Dockerfile' => [ [ 'rails_app_template', '%<snake>s' ] ],
      'Makefile' => [ TFSTATE ],
      'app/views/layouts/application.html.erb' => [ [ 'Rails App Template', '%<display>s' ] ],
      'app/views/pwa/manifest.json.erb' => [ [ 'RailsAppTemplate', '%<display>s' ] ],
      'config/application.rb' => [ [ 'module RailsAppTemplate', 'module %<camel>s' ] ],
      'config/database.yml' => [ [ 'rails_app_template', '%<snake>s' ] ],
      'config/deploy.yml' => [ [ 'rails_app_template', '%<snake>s' ] ],
      'infra/scripts/pg-backup.sh' => [ PG_BACKUP ],
      'infra/systemd/rails-app-pg-backup.service' => [ PG_BACKUP ],
      'infra/systemd/rails-app-pg-backup.timer' => [ PG_BACKUP ],
      'infra/terraform/bootstrap/README.md' => [ TFSTATE ],
      'infra/terraform/bootstrap/bootstrap.tfvars.example' => [ TFSTATE ],
      'infra/terraform/bootstrap/variables.tf' => [ TFSTATE ],
      'infra/terraform/bootstrap/versions.tf' => [ [ 'Project   = "rails-app"', 'Project   = "%<kebab>s"' ] ],
      'infra/terraform/envs/_template/env.tfvars.example' => [ [ 'app_name = "rails-app"', 'app_name = "%<kebab>s"' ], TFSTATE ],
      'infra/terraform/envs/_template/variables.tf' => [ TFSTATE ],
      'infra/terraform/modules/app/README.md' => [ PG_BACKUP ],
      'infra/terraform/modules/app/user_data.tf' => [ PG_BACKUP ]
    }.freeze
    RENAMES = {
      'infra/systemd/rails-app-pg-backup.service' => 'infra/systemd/%<kebab>s-pg-backup.service',
      'infra/systemd/rails-app-pg-backup.timer' => 'infra/systemd/%<kebab>s-pg-backup.timer'
    }.freeze

    def initialize(root:, names:)
      @root = root
      @names = names
    end

    def call
      TOKENS.map do |file, tokens|
        before = File.read(File.join(root, file))
        after = replace(file, before, tokens)
        next Edit.new(path: file, before:, after:) unless RENAMES.key?(file)

        Rename.new(from: file, to: format(RENAMES.fetch(file), **names.tokens), before:, after:)
      end
    end

    private

    attr_reader :root, :names

    def replace(file, text, tokens)
      tokens.sort_by { |token, _| -token.length }.reduce(text) do |result, (token, replacement)|
        raise MissingToken, "#{file} no longer contains #{token.inspect}; update NewApp::TemplateEdits." unless result.include?(token)

        result.gsub(token) { format(replacement, **names.tokens) }
      end
    end
  end
end
