# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Invitee accepts invitation' do
  let(:invitation) { create(:invitation, email_address: 'invitee@example.com') }

  it 'sets a password and is signed in' do
    visit invitation_acceptance_path(invitation.token)
    expect(page).to have_text('Set a password for invitee@example.com')

    set_password('a long password')

    expect(page).to have_current_path(root_path)
    expect(page).to have_text('You are signed in as invitee@example.com')
  end

  it 'sees the form again when the passwords do not match' do
    visit invitation_acceptance_path(invitation.token)
    set_password('a long password', confirmation: 'a different password')

    expect(page).to have_text("Password confirmation doesn't match Password")
  end

  it 'sees an error when an account already has that email address' do
    create(:user, email_address: 'invitee@example.com')
    visit invitation_acceptance_path(invitation.token)
    set_password('a long password')

    expect(page).to have_text('Email address has already been taken')
  end

  it 'sees the invalid-link page for an expired invitation' do
    token = invitation.token
    invitation.update!(expires_at: 1.minute.ago)
    visit invitation_acceptance_path(token)

    expect_invalid_link_page
  end

  it 'sees the invalid-link page for a used invitation' do
    token = invitation.token
    invitation.update!(accepted_at: Time.current)
    visit invitation_acceptance_path(token)

    expect_invalid_link_page
  end

  it 'sees the invalid-link page for an unknown token' do
    visit invitation_acceptance_path('not-a-token')

    expect_invalid_link_page
  end

  private
    def set_password(password, confirmation: password)
      fill_in 'Password', with: password
      fill_in 'Password confirmation', with: confirmation
      click_on 'Create account'
    end

    def expect_invalid_link_page
      expect(page).to have_text("This invite link doesn't work")
      expect(page).to have_link('Sign in')
    end
end
