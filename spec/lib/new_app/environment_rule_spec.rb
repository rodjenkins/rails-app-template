# frozen_string_literal: true

require_relative '../../../lib/new_app'

RSpec.describe NewApp::EnvironmentRule do
  before { skip 'The app is already initialized (.template-initialized exists)' if File.exist?(File.expand_path('../../../.template-initialized', __dir__)) }

  it 'accepts 2-16 lowercase letters, digits or hyphens' do
    rule = described_class.new(app_name_length: 7)

    expect(%w[production uat qa-2].map { |env| rule.call(env) }).to all(be_nil)
  end

  it 'rejects the template folder and other bad names' do
    rule = described_class.new(app_name_length: 7)

    expect(%w[_template -uat uat- Prod a].map { |env| rule.call(env) }).to all(include('Environment must be 2-16'))
  end

  it 'keeps app name plus environment within 41 characters' do
    rule = described_class.new(app_name_length: 31)

    expect([ rule.call('production'), rule.call('production1') ]).to eq([ nil, 'App name and environment together must be at most 41 characters; use an environment of at most 10.' ])
  end
end
