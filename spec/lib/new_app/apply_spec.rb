# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require_relative '../../../lib/new_app'

RSpec.describe NewApp::Apply do
  let(:root) { File.realpath(Dir.mktmpdir('apply')) }

  before do
    skip 'The app is already initialized (.template-initialized exists)' if File.exist?(File.expand_path('../../../.template-initialized', __dir__))
    File.write(File.join(root, 'kept.txt'), "old\n")
    File.write(File.join(root, 'moved.txt'), "before\n")
  end

  after { FileUtils.remove_entry(root) }

  it 'edits, renames and creates files' do
    described_class.new(root:).call(operations)

    expect(Dir.glob('**/*', base: root).sort).to eq([ 'kept.txt', 'new', 'new/dir', 'new/dir/made.txt', 'renamed.txt' ])
    expect(File.read(File.join(root, 'renamed.txt'))).to eq("after\n")
    expect(File.stat(File.join(root, 'new/dir/made.txt')).mode & 0o777).to eq(0o600)
  end

  it 'restores every file and removes what it created when a write fails' do
    failing = operations + [ NewApp::Create.new(path: 'kept.txt', content: "clash\n", mode: 0o644) ]

    expect { described_class.new(root:).call(failing) }.to raise_error(NewApp::WriteFailed, /kept.txt/)
    expect(Dir.glob('**/*', base: root).sort).to eq([ 'kept.txt', 'moved.txt' ])
    expect([ File.read(File.join(root, 'kept.txt')), File.read(File.join(root, 'moved.txt')) ]).to eq([ "old\n", "before\n" ])
  end

  it 'refuses to edit a file that changed after the review' do
    File.write(File.join(root, 'kept.txt'), "edited meanwhile\n")

    expect { described_class.new(root:).call(operations) }.to raise_error(NewApp::WriteFailed, /kept.txt changed after the review/)
    expect(File.read(File.join(root, 'kept.txt'))).to eq("edited meanwhile\n")
  end

  private

  def operations
    [
      NewApp::Edit.new(path: 'kept.txt', before: "old\n", after: "new\n"),
      NewApp::Rename.new(from: 'moved.txt', to: 'renamed.txt', before: "before\n", after: "after\n"),
      NewApp::Create.new(path: 'new/dir/made.txt', content: "made\n", mode: 0o600)
    ]
  end
end
