# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'

RSpec.describe 'bin/check_changed_coverage' do
  let(:script) { File.expand_path('../../bin/check_changed_coverage', __dir__) }
  let(:repo) { File.realpath(Dir.mktmpdir('check_changed_coverage')) }
  let(:existing_source) { "class Existing\n  def call\n    :ok\n  end\nend\n" }

  before do
    git('init', '-q', '-b', 'master')
    git('config', 'user.name', 'Spec')
    git('config', 'user.email', 'spec@example.com')
    git('config', 'commit.gpgsign', 'false')
    write('app/models/existing.rb', existing_source)
    write('.gitignore', "/coverage/\n/app/ignored/\n")
    commit_all
    git('update-ref', 'refs/remotes/origin/master', 'HEAD')
    git('checkout', '-q', '-b', 'feature')
  end

  after { FileUtils.remove_entry(repo) }

  describe 'coverage of selected files' do
    it 'passes when every line of a changed app file is covered' do
      write('app/models/widget.rb', "class Widget\n  def call; end\nend\n")
      commit_all
      write_resultset({ 'app/models/widget.rb' => [ 1, 1, nil ] })

      output, status = run_check

      expect(status.exitstatus).to eq(0)
      expect(output).to include('app/models/widget.rb')
    end

    it 'fails on an uncovered pre-existing line the branch did not change' do
      write('app/models/existing.rb', existing_source.sub('class Existing', 'class Existing # why'))
      commit_all
      write_resultset({ 'app/models/existing.rb' => [ 1, 1, 0, nil, nil ] })

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/existing.rb: uncovered lines 3')
    end

    it 'fails at 0% when a changed file is missing from the resultset' do
      write('app/models/widget.rb', "class Widget\nend\n")
      commit_all
      write_resultset({ 'app/models/other.rb' => [ 1 ] })

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/widget.rb: 0% (not in coverage/.resultset.json)')
    end

    it 'fails when the resultset is missing' do
      write('app/models/widget.rb', "class Widget\nend\n")
      commit_all

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('No coverage/.resultset.json')
    end

    it 'ignores lines between paired nocov comments' do
      write('app/models/widget.rb', "class Widget\n  # :nocov:\n  def x; end\n  # :nocov:\nend\n")
      commit_all
      write_resultset({ 'app/models/widget.rb' => [ 1, nil, 0, nil, nil ] })

      _output, status = run_check

      expect(status.exitstatus).to eq(0)
    end

    it 'reads per-line arrays and repo-relative paths' do
      write('app/models/widget.rb', "class Widget\n  def x; end\nend\n")
      commit_all
      write_resultset({ 'app/models/widget.rb' => [ 1, 0, nil ] }, relative: true, hash_form: false)

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/widget.rb: uncovered lines 2')
    end

    it 'fails when the resultset is older than the file' do
      write('app/models/widget.rb', "class Widget\n  def x; end\nend\n")
      commit_all
      write_resultset({ 'app/models/widget.rb' => [ 1, nil ] })

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/widget.rb: coverage is stale')
    end
  end

  describe 'file selection' do
    it 'checks staged and unstaged changes' do
      write('app/models/staged.rb', "class Staged\nend\n")
      git('add', 'app/models/staged.rb')
      write('app/models/existing.rb', existing_source.sub(':ok', ':changed'))
      write_resultset({ 'app/models/existing.rb' => [ 1, 1, 0, nil, nil ] })

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/staged.rb: 0%', 'app/models/existing.rb: uncovered lines 3')
    end

    it 'checks untracked files but not ignored ones' do
      write('app/untracked.rb', "class Untracked\nend\n")
      write('app/ignored/skip.rb', "class Skip\nend\n")
      write_resultset({})

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/untracked.rb: 0%')
      expect(output).not_to include('app/ignored/skip.rb')
    end

    it 'skips deleted files, committed or not' do
      write('app/models/gone.rb', "class Gone\nend\n")
      commit_all
      git('rm', '-q', 'app/models/existing.rb')
      commit_all
      FileUtils.rm(File.join(repo, 'app/models/gone.rb'))
      write_resultset({})

      output, status = run_check

      expect(status.exitstatus).to eq(0)
      expect(output).to include('No changed app Ruby files')
    end

    it 'checks the destination of a renamed file' do
      git('mv', 'app/models/existing.rb', 'app/models/renamed.rb')
      commit_all
      write_resultset({})

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/renamed.rb: 0%')
    end

    it 'ignores files outside app and non-Ruby files under app' do
      write('lib/tool.rb', "class Tool\nend\n")
      write('spec/tool_spec.rb', "1\n")
      write('app/views/home/index.html.erb', "<p>hi</p>\n")
      commit_all

      output, status = run_check

      expect(status.exitstatus).to eq(0)
      expect(output).to include('No changed app Ruby files')
    end

    it 'does not check app files changed only on the base after the merge-base' do
      git('checkout', '-q', 'master')
      write('app/models/later.rb', "class Later\nend\n")
      commit_all
      git('update-ref', 'refs/remotes/origin/master', 'HEAD')
      git('checkout', '-q', 'feature')

      output, status = run_check

      expect(status.exitstatus).to eq(0)
      expect(output).not_to include('app/models/later.rb')
    end
  end

  describe 'base ref' do
    it 'uses BASE_REF when set' do
      write('app/models/first.rb', "class First\nend\n")
      commit_all
      git('branch', 'stack-base')
      write('app/models/second.rb', "class Second\nend\n")
      commit_all
      write_resultset({})

      output, status = run_check('BASE_REF' => 'stack-base')

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/second.rb: 0%')
      expect(output).not_to include('app/models/first.rb')
    end

    it 'fails when BASE_REF does not resolve' do
      output, status = run_check('BASE_REF' => 'no-such-ref')

      expect(status.exitstatus).to eq(1)
      expect(output).to include('no-such-ref', 'git fetch origin master')
    end

    it 'falls back to local master when origin/master is missing' do
      git('update-ref', '-d', 'refs/remotes/origin/master')
      write('app/models/widget.rb', "class Widget\nend\n")
      commit_all
      write_resultset({})

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('app/models/widget.rb: 0%')
    end

    it 'fails with fetch instructions when no base exists' do
      git('update-ref', '-d', 'refs/remotes/origin/master')
      git('branch', '-q', '-D', 'master')

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('git fetch origin master')
    end

    it 'fails when the merge-base cannot be resolved' do
      git('checkout', '-q', '--orphan', 'unrelated')
      commit_all('unrelated')

      output, status = run_check

      expect(status.exitstatus).to eq(1)
      expect(output).to include('merge-base', 'git fetch origin master')
    end
  end

  private

  def git(*args)
    output, status = Open3.capture2e('git', *args, chdir: repo)
    raise "git #{args.join(' ')} failed: #{output}" unless status.success?

    output
  end

  def write(path, content)
    full = File.join(repo, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  def commit_all(message = 'change')
    git('add', '-A')
    git('commit', '-q', '--allow-empty', '-m', message)
  end

  def write_resultset(lines_by_path, relative: false, hash_form: true)
    coverage = lines_by_path.to_h do |path, lines|
      [ relative ? path : File.join(repo, path), hash_form ? { 'lines' => lines } : lines ]
    end
    write('coverage/.resultset.json', JSON.generate('RSpec' => { 'coverage' => coverage, 'timestamp' => 0 }))
  end

  def run_check(env = {})
    clean = { 'BASE_REF' => nil, 'GIT_DIR' => nil, 'GIT_WORK_TREE' => nil, 'GIT_INDEX_FILE' => nil }
    Open3.capture2e(clean.merge(env), script, chdir: repo)
  end
end
