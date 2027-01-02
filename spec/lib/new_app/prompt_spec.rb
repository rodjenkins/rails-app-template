# frozen_string_literal: true

require 'stringio'
require_relative '../../../lib/new_app'

RSpec.describe NewApp::Prompt do
  let(:output) { StringIO.new }
  let(:rule) { ->(value) { 'Must be ok.' unless value == 'ok' } }

  before { skip 'The app is already initialized (.template-initialized exists)' if File.exist?(File.expand_path('../../../.template-initialized', __dir__)) }

  it 're-prompts with the explanation until the answer is valid' do
    value = described_class.new(input: StringIO.new("bad\nok\n"), output:).call('Thing', rule:)

    expect([ value, output.string ]).to eq([ 'ok', "Thing: Must be ok.\nThing: " ])
  end

  it 'uses the default for an empty answer' do
    value = described_class.new(input: StringIO.new("\n"), output:).call('Thing', rule:, default: 'ok')

    expect([ value, output.string ]).to eq([ 'ok', 'Thing [ok]: ' ])
  end

  it 'aborts at the end of input' do
    prompt = described_class.new(input: StringIO.new(''), output:)

    expect { prompt.call('Thing', rule:) }.to raise_error(NewApp::Aborted)
  end
end
