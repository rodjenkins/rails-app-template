# frozen_string_literal: true

require_relative '../../../lib/new_app'

RSpec.describe NewApp::AppNameRule do
  subject(:rule) { described_class.new(taken_constant: ->(name) { %w[Rails User].include?(name) }) }

  before { skip 'The app is already initialized (.template-initialized exists)' if File.exist?(File.expand_path('../../../.template-initialized', __dir__)) }

  it 'accepts snake_case names of 2 to 31 characters' do
    expect([ 'my_shop', 'ab', 'my_2shop', "a#{'b' * 30}" ].map { |name| rule.call(name) }).to all(be_nil)
  end

  it 'rejects names that are not snake_case or are too long' do
    expect([ 'MyShop', 'my-shop', '2shop', 'a', "a#{'b' * 31}", '' ].map { |name| rule.call(name) }).to all(include('must be snake_case'))
  end

  it 'rejects a trailing or repeated underscore' do
    expect([ 'my_shop_', 'my__shop' ].map { |name| rule.call(name) }).to all(include('no repeated underscores'))
  end

  it 'rejects the template names' do
    expect(rule.call('rails_app_template')).to include('rails_app_template is reserved')
  end

  it 'rejects a name whose CamelCase form is a taken constant' do
    expect(rule.call('user')).to include('User is already a Ruby or Rails constant')
  end
end
