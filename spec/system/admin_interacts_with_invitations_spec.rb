# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin interacts with invitations' do
  it 'creates an invitation, gets the link and sees it on the list' do
    sign_in_as create(:user, :admin)
    click_on 'Invitations'
    expect(page).to have_text('No invitations yet.')

    create_invitation('new.person@example.com')

    expect(page).to have_text('Invite link for new.person@example.com')
    expect(find('#invitation_url').value).to start_with('http://www.example.com/invitations/')

    click_on 'Back to invitations'
    expect(page).to have_text('new.person@example.com')
    expect(page).to have_text('Open until')
  end

  it 'sees the form again for an invalid email address' do
    sign_in_as create(:user, :admin)
    visit invitations_path
    create_invitation('not-an-email')

    expect(page).to have_text('Email address is invalid')
    expect(Invitation.count).to eq(0)
  end

  it 'sees the form again for an email that already has an account' do
    create(:user, email_address: 'taken@example.com')
    sign_in_as create(:user, :admin)
    visit invitations_path
    create_invitation('taken@example.com')

    expect(page).to have_text('Email address already has an account')
    expect(page).to have_button('Create invite link')
    expect(Invitation.count).to eq(0)
  end

  it 'sees the form again for an existing account email in a different case' do
    create(:user, email_address: 'taken@example.com')
    sign_in_as create(:user, :admin)
    visit invitations_path
    create_invitation('  Taken@Example.COM ')

    expect(page).to have_text('Email address already has an account')
    expect(Invitation.count).to eq(0)
  end

  it 'sees accepted and expired invitations on the list' do
    create(:invitation, email_address: 'accepted@example.com', accepted_at: Time.current)
    create(:invitation, email_address: 'expired@example.com').update!(expires_at: 1.day.ago)
    sign_in_as create(:user, :admin)
    visit invitations_path

    expect(page).to have_text('Accepted')
    expect(page).to have_text('Expired')
  end

  private
    def create_invitation(email_address)
      click_on 'New invitation'
      fill_in 'Email address', with: email_address
      click_on 'Create invite link'
    end
end
