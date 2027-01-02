# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'tmpdir'

# make new_app saves the AWS profile in the gitignored
# config/new_app.local.yml. The Makefile falls back to it only when
# AWS_PROFILE is unset. check_profile makes no AWS call.
RSpec.describe 'Developer uses the saved AWS profile' do
  let(:work) { File.realpath(Dir.mktmpdir('aws_profile')) }

  before do
    FileUtils.cp(File.expand_path('../../Makefile', __dir__), work)
    FileUtils.mkdir_p(File.join(work, 'config'))
  end

  after { FileUtils.remove_entry(work) }

  it 'uses the saved profile when AWS_PROFILE is unset' do
    save_profile('aws_profile: shop-admin')

    expect(check_profile(nil)).to include('AWS_PROFILE=shop-admin')
  end

  it 'prefers an explicit AWS_PROFILE' do
    save_profile('aws_profile: shop-admin')

    expect(check_profile('other-profile')).to include('AWS_PROFILE=other-profile')
  end

  it 'behaves as before without the local file' do
    expect(check_profile(nil)).to include('AWS_PROFILE is empty')
  end

  it 'ignores a saved profile with characters the profile rule rejects' do
    save_profile('aws_profile: bad;touch pwned')

    expect(check_profile(nil)).to include('AWS_PROFILE is empty')
  end

  private

  def save_profile(line)
    File.write(File.join(work, 'config/new_app.local.yml'), "#{line}\n")
  end

  def check_profile(profile)
    output, = Open3.capture2e({ 'AWS_PROFILE' => profile }, 'make', '--no-print-directory', 'check_profile', chdir: work)
    output
  end
end
