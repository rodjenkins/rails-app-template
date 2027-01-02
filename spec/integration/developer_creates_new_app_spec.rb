# frozen_string_literal: true

require 'active_support'
require 'active_support/encrypted_configuration'
require 'digest'
require 'fileutils'
require 'open3'
require 'tmpdir'

# Runs `make new_app` in a throwaway git copy of this repo, with scripted
# answers and a local copy of AWS's install guide, so nothing here touches
# the network, AWS or the real working tree.
RSpec.describe 'Developer creates a new app' do
  RSpec::Matchers.define_negated_matcher :exclude, :include

  let(:work) { File.realpath(Dir.mktmpdir('new_app')) }
  let(:answers) { "my_shop\nshop.example.net\nshop-admin\n\n\n" }
  let(:throwaway_fingerprint) { generate_key('New App Spec <new-app-spec@example.com>', '1y') }
  let(:committed_key) { export_key(throwaway_fingerprint) }
  let(:renewed_key) do
    committed_key
    gpg('--quick-set-expire', throwaway_fingerprint, '2y')
    export_key(throwaway_fingerprint)
  end

  before do
    copy_repo
    pin_throwaway_aws_key
    commit_all('Copy of the template')
    write_guide_page(renewed_key)
  end

  after do
    FileUtils.chmod_R('u+w', work)
    FileUtils.remove_entry(work)
  end

  describe 'in the uninitialized template' do
    before { skip 'The app is already initialized (.template-initialized exists)' if template_initialized? }

    it 'shows every value and file change, and writes nothing when declined' do
      before_run = snapshot

      output, status = new_app("#{answers}n\n")

      expect(status.exitstatus).not_to eq(0)
      expect(output).to include('my_shop', 'my-shop', 'MyShop', 'My Shop', 'shop.example.net', 'shop-admin', 'us-east-2', 'production')
      expect(output).to include('--- a/config/application.rb', '+module MyShop', '+++ b/infra/systemd/my-shop-pg-backup.timer')
      expect(output).to include('+++ b/infra/terraform/envs/production/env.tfvars (gitignored)', 'config/master.key (gitignored, contents not shown)')
      expect(output).to include('Apply these changes? [y/N]', 'Nothing was written.')
      expect(snapshot).to eq(before_run)
    end

    it 'writes nothing until the operator approves' do
      before_run = snapshot

      _output, status = new_app(answers)

      expect(status.exitstatus).not_to eq(0)
      expect(snapshot).to eq(before_run)
    end

    it 'renames the app everywhere in table A once approved' do
      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).to eq(0), output
      expect(read('config/application.rb')).to include('module MyShop')
      expect(read('config/database.yml')).to include('my_shop_development', 'my_shop_test', 'my_shop_production', 'username: my_shop')
      expect(read('config/deploy.yml')).to include('POSTGRES_USER: my_shop', 'POSTGRES_DB: my_shop_production')
      expect(read('.devcontainer/devcontainer.json')).to include('my-shop (Rails, Postgres', 'my-shop-claude-config')
      expect(template_identifiers_left).to be_empty
    end

    it 'renames the systemd units and the Terraform names' do
      _output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).to eq(0)
      expect(tracked_files).to include('infra/systemd/my-shop-pg-backup.service', 'infra/systemd/my-shop-pg-backup.timer')
      expect(tracked_files.grep(/rails-app-pg-backup/)).to be_empty
      expect(read('infra/terraform/envs/_template/env.tfvars.example')).to include('app_name = "my-shop"', '"my-shop-tfstate"')
      expect(read('infra/terraform/bootstrap/versions.tf')).to include('Project   = "my-shop"')
      expect(read('infra/terraform/modules/app/user_data.tf')).to include('/etc/default/my-shop-pg-backup')
    end

    it 'creates the production environment by default, with the local settings gitignored' do
      _output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).to eq(0)
      expect(tracked_files).to include('infra/terraform/envs/production/main.tf', 'infra/terraform/envs/production/.terraform.lock.hcl', 'config/deploy.production.yml')
      expect(read('infra/terraform/envs/production/env.tfvars')).to include('domain = "shop.example.net"', 'aws_region = "us-east-2"', 'app_name = "my-shop"')
      expect(read('infra/terraform/bootstrap/bootstrap.tfvars')).to include('aws_region = "us-east-2"', '"my-shop-tfstate"')
      expect(read('config/new_app.local.yml')).to eq("aws_profile: shop-admin\n")
      expect(ignored?('infra/terraform/envs/production/env.tfvars', 'infra/terraform/bootstrap/bootstrap.tfvars', 'config/new_app.local.yml', 'config/master.key', 'config/credentials.yml.enc')).to be(true)
    end

    it 'creates a custom environment in a custom region' do
      _output, status = new_app("my_shop\nshop.example.net\nshop-admin\neu-central-1\nuat\ny\n")

      expect(status.exitstatus).to eq(0)
      expect(File).to exist(path('infra/terraform/envs/uat/main.tf'))
      expect(File).to exist(path('config/deploy.uat.yml'))
      expect(File).not_to exist(path('infra/terraform/envs/production'))
      expect(read('infra/terraform/envs/uat/env.tfvars')).to include('aws_region = "eu-central-1"')
      expect(read('.template-initialized')).to eq("app_name: my_shop\nenvironment: uat\n")
    end

    it 're-prompts on invalid answers' do
      output, status = new_app("MyShop\nrails_app\nmy__shop\nrails\nmy_shop\nhttps://shop.example.net\nshop.example.net\nbad profile\nshop-admin\nus-east\n\n_template\n\ny\n")

      expect(status.exitstatus).to eq(0), output
      expect(output).to include('App name must be snake_case', 'rails_app is reserved', 'no repeated', 'Rails is already a Ruby or Rails constant')
      expect(output).to include('Domain must be a lowercase hostname', 'AWS profile may contain only', 'Region must look like', 'Environment must be 2-16')
    end

    it 'generates a fresh master key and credentials that decrypt, without printing them' do
      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).to eq(0)
      expect(File.stat(path('config/master.key')).mode & 0o777).to eq(0o600)
      expect(credentials.secret_key_base).to match(/\A\h{128}\z/)
      expect(output).not_to include(read('config/master.key').strip)
    end

    it 'replaces the AWS CLI key with the renewed copy of the pinned key' do
      _output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).to eq(0)
      expect(read('.devcontainer/awscli-public-key.asc')).to eq(renewed_key)
    end

    it 'rewrites the README for the new app' do
      _output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).to eq(0)
      expect(read('README.md')).to start_with("# My Shop\n")
      expect(read('README.md')).not_to include('template-only', 'app-only', 'This repo is public', 'Create a new repo from this template')
      expect(read('README.md')).to include('infra/terraform/envs/production/', 'make deploy ENV=production', 'my-shop/production/rails-master-key')
      expect(read('README.md')).not_to include('shop.example.net', 'shop-admin')
    end

    it 'prints the next steps, and every target it names exists' do
      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).to eq(0)
      expect(output).to include('make bootstrap_plan && make bootstrap_apply', 'make plan ENV=production && make apply ENV=production')
      expect(output).to include('make dns ENV=production', 'make setup ENV=production', 'make deploy ENV=production')
      expect(output.split('Next steps').last.scan(/make ([a-z_]+)/).flatten.uniq - make_targets).to be_empty
    end

    it 'refuses a second run after the marker is removed' do
      new_app("#{answers}y\n")
      FileUtils.rm(path('.template-initialized'))
      commit_all('Initialized, marker removed')
      before_run = snapshot

      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).not_to eq(0)
      expect(output).to include('config/application.rb no longer declares module RailsAppTemplate')
      expect(snapshot).to eq(before_run)
    end

    it 'refuses a dirty working tree before prompting' do
      File.write(path('notes.txt'), "draft\n")
      before_run = snapshot

      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).not_to eq(0)
      expect(output).to include('The working tree is not clean').and exclude('App name')
      expect(snapshot).to eq(before_run)
    end

    it 'refuses when a destination already exists' do
      FileUtils.cp(path('config/deploy.example.yml'), path('config/deploy.production.yml'))
      commit_all('Existing deploy file')
      before_run = snapshot

      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).not_to eq(0)
      expect(output).to include('config/deploy.production.yml already exists')
      expect(snapshot).to eq(before_run)
    end

    it 'refuses to run in the template repo itself' do
      git('remote', 'add', 'origin', 'git@github.com:rodjenkins/rails-app-template.git')
      before_run = snapshot

      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).not_to eq(0)
      expect(output).to include('origin is rodjenkins/rails-app-template')
      expect(snapshot).to eq(before_run)
    end

    it 'fails before writing when the AWS key does not match the pinned fingerprint' do
      write_guide_page(other_key)
      before_run = snapshot

      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).not_to eq(0)
      expect(output).to include('does not match the pinned fingerprint').and exclude('Apply these changes?')
      expect(snapshot).to eq(before_run)
    end

    it 'restores the working tree when a write fails partway' do
      FileUtils.chmod('a-w', path('infra/systemd'))
      before_run = snapshot

      output, status = new_app("#{answers}y\n")

      expect(status.exitstatus).not_to eq(0)
      expect(output).to include('Restored the working tree')
      expect(snapshot).to eq(before_run)
    end

    it 'lists the new targets in make help' do
      output, _status = Open3.capture2e('make', 'help', chdir: app)

      expect(output).to include('new_app', 'refresh_aws_key')
    end
  end

  # Runs in the template and in every app made from it.
  it 'refuses to run again once the marker exists' do
    add_marker unless template_initialized?
    before_run = snapshot

    output, status = new_app("#{answers}y\n")

    expect(status.exitstatus).not_to eq(0)
    expect(output).to include('already initialized')
    expect(snapshot).to eq(before_run)
  end

  private

  def new_app(input)
    env = { 'AWS_PROFILE' => nil, 'NEW_APP_AWS_KEY_PAGE' => guide_page, 'RAILS_MASTER_KEY' => nil }
    Open3.capture2e(env, 'make', '--no-print-directory', 'new_app', stdin_data: input, chdir: app)
  end

  def copy_repo
    files, = Open3.capture2('git', 'ls-files', '-z', '--cached', '--others', '--exclude-standard', chdir: source_root)
    files.split("\0").each do |file|
      source = File.join(source_root, file)
      next unless File.file?(source)

      FileUtils.mkdir_p(File.dirname(path(file)))
      FileUtils.cp(source, path(file), preserve: true)
    end
    git('init', '-q', '-b', 'master')
    git('config', 'user.name', 'Spec')
    git('config', 'user.email', 'spec@example.com')
    git('config', 'commit.gpgsign', 'false')
  end

  def pin_throwaway_aws_key
    File.write(path('.devcontainer/awscli-public-key.asc'), committed_key)
    dockerfile = read('.devcontainer/Dockerfile').sub(/^ARG AWSCLI_PGP_FINGERPRINT=\h+$/, "ARG AWSCLI_PGP_FINGERPRINT=#{throwaway_fingerprint}")
    File.write(path('.devcontainer/Dockerfile'), dockerfile)
  end

  def other_key
    export_key(generate_key('Someone Else <someone@example.com>', '2y'))
  end

  def generate_key(uid, expiry)
    FileUtils.mkdir_p(gnupg_home, mode: 0o700)
    gpg('--quick-gen-key', uid, 'ed25519', 'sign', expiry)
    gpg('--list-keys', '--with-colons', uid).lines.grep(/\Afpr:/).first.split(':')[9]
  end

  def export_key(fingerprint)
    gpg('--armor', '--export', fingerprint)
  end

  def gpg(*args)
    output, status = Open3.capture2e('gpg', '--homedir', gnupg_home, '--batch', '--passphrase', '', '--pinentry-mode', 'loopback', *args)
    raise "gpg #{args.first} failed: #{output}" unless status.success?

    output
  end

  # AWS embeds the key, indented, in more than one place of the guide.
  def write_guide_page(key)
    indented = key.lines.map { |line| "   #{line}" }.join
    File.write(guide_page, "# Installing the AWS CLI\n\n1. Import the key:\n\n#{indented}\n2. Again, for macOS:\n\n#{indented}")
  end

  def add_marker
    File.write(path('.template-initialized'), "app_name: my_shop\nenvironment: production\n")
    commit_all('Marker')
  end

  def commit_all(message)
    git('add', '-A')
    git('commit', '-q', '-m', message)
  end

  def git(*args)
    output, status = Open3.capture2e('git', *args, chdir: app)
    raise "git #{args.first} failed: #{output}" unless status.success?

    output
  end

  def snapshot
    Dir.glob('**/*', File::FNM_DOTMATCH, base: app).reject { |file| file.split('/').include?('.git') || file.end_with?('.') }.sort.to_h do |file|
      full = path(file)
      [ file, [ File.stat(full).mode, File.file?(full) ? Digest::SHA256.file(full).hexdigest : :dir ] ]
    end
  end

  # The new command's own code and specs keep the template names on purpose.
  def template_identifiers_left
    identifiers = /RailsAppTemplate|rails_app_template|rails-app|Rails App Template/
    git('add', '-A')
    hits, = Open3.capture2('git', 'grep', '-n', '-I', '-E', identifiers.source, chdir: app)
    hits.lines.reject { |line| line.match?(%r{\A(lib/new_app|bin/new-app|bin/refresh-aws-key|spec/)}) }
        .map { |line| line.gsub('rodjenkins/rails-app-template', '') }.grep(identifiers)
  end

  def credentials
    ActiveSupport::EncryptedConfiguration.new(
      config_path: path('config/credentials.yml.enc'), key_path: path('config/master.key'),
      env_key: 'NEW_APP_SPEC_UNSET_KEY', raise_if_missing_key: true
    )
  end

  def tracked_files
    git('add', '-A')
    git('ls-files').lines(chomp: true)
  end

  def ignored?(*files)
    files.all? { |file| system('git', 'check-ignore', '-q', file, chdir: app) }
  end

  def make_targets
    read('Makefile').scan(/^([a-z_]+):/).flatten
  end

  def template_initialized?
    File.exist?(File.join(source_root, '.template-initialized'))
  end

  def read(file)
    File.read(path(file))
  end

  def path(file)
    File.join(app, file)
  end

  def app = File.join(work, 'app')

  def gnupg_home = File.join(work, 'gnupg')

  def guide_page = File.join(work, 'getting-started-install.md')

  def source_root = File.expand_path('../..', __dir__)
end
