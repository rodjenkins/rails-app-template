# frozen_string_literal: true

require 'open3'
require_relative '../../lib/new_app'

# make new_app renames the template from an explicit inventory
# (NewApp::TemplateEdits). A new file that names the template would be left
# behind by the rename, so it fails here until it is added to the inventory.
RSpec.describe 'Template identifiers' do
  let(:root) { File.expand_path('../..', __dir__) }
  let(:identifiers) { /RailsAppTemplate|rails_app_template|rails-app|Rails App Template/ }
  # Names the source template, not the app, so it stays after the rename.
  let(:allowed_phrase) { 'rodjenkins/rails-app-template' }
  let(:inventory) { NewApp::TemplateEdits::TOKENS.keys + NewApp::TemplateEdits::RENAMES.keys + [ 'README.md' ] }
  let(:own_code) { %r{\A(lib/new_app(\.rb|/)|bin/new-app\z|bin/refresh-aws-key\z|spec/)} }

  before { skip 'The app is already initialized (.template-initialized exists)' if File.exist?(File.join(root, '.template-initialized')) }

  it 'appears only in files that make new_app rewrites' do
    expect(stray_files).to be_empty
  end

  it 'still matches every token make new_app replaces' do
    missing = NewApp::TemplateEdits::TOKENS.flat_map do |file, tokens|
      tokens.reject { |token, _replacement| File.read(File.join(root, file)).include?(token) }.map { |token, _| "#{file}: #{token}" }
    end

    expect(missing).to be_empty
  end

  private

  def stray_files
    (tracked_files - inventory).reject { |file| file.match?(own_code) }.select do |file|
      full = File.join(root, file)
      File.file?(full) && File.read(full, mode: 'rb').gsub(allowed_phrase.b, '').match?(identifiers)
    end
  end

  def tracked_files
    files, = Open3.capture2('git', 'ls-files', '-z', '--cached', '--others', '--exclude-standard', chdir: root)
    files.split("\0")
  end
end
