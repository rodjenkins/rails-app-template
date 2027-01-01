require 'rails_helper'

RSpec.describe Invitation do
  subject(:invitation) { create(:invitation) }

  it { is_expected.to belong_to(:invited_by).class_name('User').inverse_of(:invitations) }
  it { is_expected.to validate_presence_of(:email_address) }
  it { is_expected.to have_db_index(:token_digest).unique }

  it 'stores only the SHA-256 digest of its token' do
    expect(invitation.token).to be_present
    expect(invitation.token_digest).to eq(Digest::SHA256.hexdigest(invitation.token))
  end

  it 'expires after 7 days' do
    freeze_time do
      expect(create(:invitation).expires_at).to eq(7.days.from_now)
    end
  end

  it 'is found by its raw token' do
    expect(described_class.find_by_token(invitation.token)).to eq(invitation)
    expect(described_class.find_by_token(invitation.token_digest)).to be_nil
  end

  it 'is usable until it expires' do
    expect(invitation).to be_usable
    travel_to(invitation.expires_at + 1.second) { expect(invitation).not_to be_usable }
  end

  it 'is refused from the invite form for an email that already has an account' do
    create(:user, email_address: 'taken@example.com')
    invitation = build(:invitation, email_address: ' Taken@Example.com ')

    expect(invitation.valid?(%i[create invite])).to be(false)
    expect(invitation.errors[:email_address]).to include('already has an account')
  end

  it 'stays valid when an account is created for its email later' do
    create(:user, email_address: invitation.email_address)

    expect(invitation).to be_valid
  end

  it 'is not usable once accepted' do
    invitation.update!(accepted_at: Time.current)
    expect(invitation).not_to be_usable
  end
end
