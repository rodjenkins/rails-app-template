# frozen_string_literal: true

module NewApp
  # Refuses, before any prompt, a repo that make new_app must not touch.
  # A rerun must never rename an app: after a deploy that would point it at
  # other databases, state buckets, volumes and secrets.
  class Preflight
    TEMPLATE_MODULE = /^module RailsAppTemplate$/
    TEMPLATE_ORIGIN = %r{[/:]rodjenkins/rails-app-template(\.git)?/?\z}
    LOCAL_FILES = %w[config/master.key config/credentials.yml.enc config/new_app.local.yml infra/terraform/bootstrap/bootstrap.tfvars].freeze

    def initialize(root:, git:)
      @root = root
      @git = git
    end

    def call
      refuse("This app is already initialized (#{MARKER} exists); make new_app runs once.") if exist?(MARKER)
      refuse('config/application.rb no longer declares module RailsAppTemplate, so this app was already renamed.') unless renamable?
      LOCAL_FILES.each { |file| refuse("#{file} already exists; make new_app never overwrites it.") if exist?(file) }
      refuse('The working tree is not clean. Commit or stash your changes first (git status).') unless clean?
      refuse('origin is rodjenkins/rails-app-template. Run make new_app in a new repo created from the template.') if template_origin?
    end

    private

    attr_reader :root, :git

    def renamable?
      exist?('config/application.rb') && File.read(File.join(root, 'config/application.rb')).match?(TEMPLATE_MODULE)
    end

    def clean?
      output, ok = git.call('status', '--porcelain', '--untracked-files=all')
      refuse('make new_app needs a git repo: git status failed.') unless ok
      output.empty?
    end

    def template_origin?
      url, ok = git.call('remote', 'get-url', 'origin')
      ok && url.strip.match?(TEMPLATE_ORIGIN)
    end

    def exist?(file)
      File.exist?(File.join(root, file))
    end

    def refuse(message)
      raise Refused, message
    end
  end
end
