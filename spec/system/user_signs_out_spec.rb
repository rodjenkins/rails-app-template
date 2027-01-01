# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'User signs out' do
  it 'signs out and must sign in again to see the home page' do
    sign_in_as create(:user)
    click_on 'Sign out'

    expect(page).to have_current_path(new_session_path)

    visit root_path
    expect(page).to have_current_path(new_session_path)
  end
end
