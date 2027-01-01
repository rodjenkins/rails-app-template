# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'User interacts with invitations' do
  it 'does not see the invitations pages without admin' do
    sign_in_as create(:user)
    visit invitations_path

    expect(page).to have_http_status(:forbidden)
  end
end
