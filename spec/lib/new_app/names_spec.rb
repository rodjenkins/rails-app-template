# frozen_string_literal: true

require_relative '../../../lib/new_app'

RSpec.describe NewApp::Names do
  before { skip 'The app is already initialized (.template-initialized exists)' if File.exist?(File.expand_path('../../../.template-initialized', __dir__)) }

  it 'derives every form from the snake_case name' do
    names = described_class.new(snake: 'my_shop')

    expect([ names.kebab, names.camel, names.display ]).to eq([ 'my-shop', 'MyShop', 'My Shop' ])
  end

  it 'capitalizes only the first letter of each part' do
    expect(described_class.new(snake: 'my_2shop').camel).to eq('My2shop')
  end
end
