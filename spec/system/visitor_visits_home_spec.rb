# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Visitor visits home' do
  it 'is sent to sign in and lands on home after signing in' do
    user = create(:user)

    visit root_path
    expect(page).to have_current_path(new_session_path)

    sign_in_from_current_page(user)
    expect(page).to have_current_path(root_path)
    expect(page).to have_text("You are signed in as #{user.email_address}")
  end

  it 'is refused with a wrong password' do
    user = create(:user)
    visit new_session_path
    fill_in 'email_address', with: user.email_address
    fill_in 'password', with: 'not the password'
    click_on 'Sign in'

    expect(page).to have_current_path(new_session_path)
    expect(page).to have_text('Try another email address or password.')
  end

  private
    def sign_in_from_current_page(user)
      fill_in 'email_address', with: user.email_address
      fill_in 'password', with: user.password
      click_on 'Sign in'
    end
end
