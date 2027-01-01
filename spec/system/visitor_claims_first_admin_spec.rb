# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Visitor claims the first admin' do
  let(:setup_token) { 'test-setup-token' }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('SETUP_TOKEN').and_return(setup_token)
  end

  it 'is sent from the home page to setup and becomes a signed-in admin with the setup token' do
    visit root_path
    expect(page).to have_current_path(new_setup_path)

    submit_setup(token: setup_token)

    expect(page).to have_current_path(root_path)
    expect(page).to have_text('You are signed in as first@example.com')
    expect(page).to have_link('Invitations')
  end

  it 'finds the setup page from sign-in' do
    visit new_session_path
    click_on 'Set up the first admin'
    expect(page).to have_current_path(new_setup_path)
  end

  it 'is refused with a wrong setup token' do
    visit new_setup_path
    submit_setup(token: 'wrong-token')

    expect(page).to have_text('The setup token is not valid.')
    expect(User.count).to eq(0)
  end

  it 'is refused with a missing setup token' do
    visit new_setup_path
    submit_setup(token: '')

    expect(page).to have_text('The setup token is not valid.')
    expect(User.count).to eq(0)
  end

  it 'is sent to sign in once the app is set up' do
    create(:user)
    visit new_setup_path

    expect(page).to have_current_path(new_session_path)
    expect(page).to have_text('This app is already set up. Sign in.')
  end

  private
    def submit_setup(token:)
      fill_in 'Setup token', with: token
      fill_in 'Email address', with: 'first@example.com'
      fill_in 'Password', with: 'a long password'
      fill_in 'Password confirmation', with: 'a long password'
      click_on 'Create admin account'
    end
end
