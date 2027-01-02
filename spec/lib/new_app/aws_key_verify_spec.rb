# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'tmpdir'
require_relative '../../../lib/new_app'

# Throwaway keys made at run time stand in for AWS's key; no network.
# Runs in the template and in every app made from it (make refresh_aws_key).
RSpec.describe NewApp::AwsKeyVerify do
  let(:work) { File.realpath(Dir.mktmpdir('aws_key')) }
  let(:root) { File.join(work, 'repo') }
  let(:gnupg_home) { File.join(work, 'gnupg') }
  let(:page) { File.join(work, 'page.md') }
  let(:now) { Time.now }
  let(:fingerprint) { generate_key('Pinned <pinned@example.com>', '1y') }
  let(:committed_key) { export_key(fingerprint) }

  before do
    FileUtils.mkdir_p(File.join(root, '.devcontainer'))
    File.write(File.join(root, '.devcontainer/Dockerfile'), "FROM scratch\nARG AWSCLI_PGP_FINGERPRINT=#{fingerprint}\n")
    File.write(File.join(root, '.devcontainer/awscli-public-key.asc'), committed_key)
  end

  after { FileUtils.remove_entry(work) }

  it 'returns the page copy when it matches the pinned key' do
    write_page(committed_key)

    expect(verify).to eq(committed_key)
  end

  it 'returns a renewed copy of the pinned key' do
    committed_key
    write_page(renew(fingerprint, '2y'))

    expect(verify).to eq(export_key(fingerprint))
  end

  it 'fails on a key with another fingerprint' do
    write_page(export_key(generate_key('Other <other@example.com>', '2y')))

    expect { verify }.to raise_error(NewApp::KeyCheckFailed, /does not match the pinned fingerprint #{fingerprint}/)
  end

  it 'fails when any key on the page has another fingerprint' do
    write_page(committed_key, export_key(generate_key('Other <other@example.com>', '2y')))

    expect { verify }.to raise_error(NewApp::KeyCheckFailed, /does not match the pinned fingerprint/)
  end

  it 'fails on an expired key' do
    write_page(committed_key)

    expect { verify(at: now + (2 * 365 * 24 * 3600)) }.to raise_error(NewApp::KeyCheckFailed, /has expired/)
  end

  it 'fails on a key that expires earlier than the committed one' do
    committed_key
    write_page(renew(fingerprint, '6m'))

    expect { verify }.to raise_error(NewApp::KeyCheckFailed, /expires earlier than the committed key/)
  end

  it 'fails on a revoked key' do
    committed_key
    revoke(fingerprint)
    write_page(export_key(fingerprint))

    expect { verify }.to raise_error(NewApp::KeyCheckFailed, /is revoked/)
  end

  it 'fails when the page has no key' do
    File.write(page, "# Installing the AWS CLI\n")

    expect { verify }.to raise_error(NewApp::KeyCheckFailed, /No PGP public key block/)
  end

  it 'fails when the download fails' do
    expect { verify }.to raise_error(NewApp::KeyCheckFailed, /Could not read/)
  end

  private

  def verify(at: now)
    described_class.new(root:, page: NewApp::AwsKeyPage.new(location: page), now: at).call
  end

  def write_page(*keys)
    File.write(page, keys.map { |key| "1. Import the key:\n\n#{key.lines.map { |line| "   #{line}" }.join}\n" }.join)
  end

  def generate_key(uid, expiry)
    FileUtils.mkdir_p(gnupg_home, mode: 0o700)
    gpg('--quick-gen-key', uid, 'ed25519', 'sign', expiry)
    gpg('--list-keys', '--with-colons', uid).lines.grep(/\Afpr:/).first.split(':')[9]
  end

  def renew(key_fingerprint, expiry)
    gpg('--quick-set-expire', key_fingerprint, expiry)
    export_key(key_fingerprint)
  end

  def export_key(key_fingerprint)
    gpg('--armor', '--export', key_fingerprint)
  end

  # gpg writes the revocation certificate with its armor lines escaped
  # (":-----BEGIN"), so it can't be imported by accident.
  def revoke(key_fingerprint)
    certificate = File.join(gnupg_home, 'openpgp-revocs.d', "#{key_fingerprint}.rev")
    File.write(certificate, File.read(certificate).gsub(/^:-----/, '-----'))
    gpg('--import', certificate)
  end

  def gpg(*args)
    output, status = Open3.capture2e('gpg', '--homedir', gnupg_home, '--batch', '--passphrase', '', '--pinentry-mode', 'loopback', *args)
    raise "gpg #{args.first} failed: #{output}" unless status.success?

    output
  end
end
