# frozen_string_literal: true

require 'fileutils'
require 'stringio'
require 'tmpdir'
require_relative '../../../lib/new_app'

# Runs in the template and in every app made from it.
RSpec.describe NewApp::RefreshAwsKey do
  let(:root) { File.realpath(Dir.mktmpdir('refresh_aws_key')) }
  let(:output) { StringIO.new }
  let(:key_file) { File.join(root, '.devcontainer/awscli-public-key.asc') }
  let(:verify) { instance_double(NewApp::AwsKeyVerify) }

  before do
    FileUtils.mkdir_p(File.dirname(key_file))
    File.write(key_file, "committed key\n")
    allow(NewApp::AwsKeyVerify).to receive(:new).and_return(verify)
  end

  after { FileUtils.remove_entry(root) }

  it 'replaces the committed key with the verified copy' do
    allow(verify).to receive(:call).and_return("renewed key\n")

    expect(refresh).to eq(0)
    expect(File.read(key_file)).to eq("renewed key\n")
    expect(output.string).to include('Replaced .devcontainer/awscli-public-key.asc')
  end

  it 'leaves a current key alone' do
    allow(verify).to receive(:call).and_return("committed key\n")

    expect(refresh).to eq(0)
    expect(output.string).to include('already')
  end

  it 'writes nothing when the check fails' do
    allow(verify).to receive(:call).and_raise(NewApp::KeyCheckFailed, 'does not match the pinned fingerprint')

    expect(refresh).to eq(1)
    expect(File.read(key_file)).to eq("committed key\n")
    expect(output.string).to include('does not match', 'Nothing was written.')
  end

  private

  def refresh
    described_class.new(root:, output:, page: NewApp::AwsKeyPage.new(location: File.join(root, 'page.md'))).call
  end
end
