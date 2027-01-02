# frozen_string_literal: true

require_relative '../../../lib/new_app'

RSpec.describe NewApp::ReadmeRewrite do
  let(:answers) do
    NewApp::Answers.new(names: NewApp::Names.new(snake: 'my_shop'), domain: 'shop.example.net', aws_profile: 'shop-admin', region: 'us-east-2', environment: 'uat')
  end
  let(:readme) do
    <<~MARKDOWN
      # rails-app-template

      <!-- BEGIN template-only -->
      Template notes.
      <!-- END template-only -->

      <!-- BEGIN app-only
      App notes for <env>.
      END app-only -->

      Run `make deploy ENV=<env>`; secrets are under `<app_name>/<env>/`.
    MARKDOWN
  end

  before { skip 'The app is already initialized (.template-initialized exists)' if File.exist?(File.expand_path('../../../.template-initialized', __dir__)) }

  it 'titles the README, drops template-only blocks and keeps app-only ones' do
    expect(described_class.new(answers:).call(readme)).to eq(<<~MARKDOWN)
      # My Shop

      App notes for uat.

      Run `make deploy ENV=uat`; secrets are under `my-shop/uat/`.
    MARKDOWN
  end

  it 'fails when the title is not the template title' do
    expect { described_class.new(answers:).call("# Other\n") }.to raise_error(NewApp::MissingToken, /README.md/)
  end
end
