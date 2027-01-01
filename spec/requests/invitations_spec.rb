require 'rails_helper'

RSpec.describe 'Invitations' do
  let(:admin) { create(:user, :admin) }
  let(:password_params) { { user: { password: 'invitee password', password_confirmation: 'invitee password' } } }

  def create_invite_link(email = 'new@example.com')
    post invitations_path, params: { invitation: { email_address: email } }
    Nokogiri::HTML(response.body).at_css('#invitation_url')['value']
  end

  describe 'creating invites' do
    it 'lets an admin create a one-time link' do
      sign_in_as admin
      link = nil
      expect { link = create_invite_link }.to change(Invitation, :count).by(1)
      expect(response).to have_http_status(:created)
      expect(response.headers['Cache-Control']).to include('no-store')
      expect(link).to start_with('http://www.example.com/invitations/')
    end

    it 'does not store the raw token' do
      sign_in_as admin
      token = create_invite_link.split('/').last
      expect(Invitation.sole.token_digest).to eq(Digest::SHA256.hexdigest(token))
      expect(Invitation.where(token_digest: token)).to be_empty
    end

    it 'lets an admin list invites and open the form' do
      sign_in_as admin
      get invitations_path
      expect(response).to have_http_status(:ok)
      get new_invitation_path
      expect(response).to have_http_status(:ok)
    end

    it 'gives a non-admin 403 on every invitation page' do
      sign_in_as create(:user)
      get invitations_path
      expect(response).to have_http_status(:forbidden)
      get new_invitation_path
      expect(response).to have_http_status(:forbidden)
      expect { post invitations_path, params: { invitation: { email_address: 'x@example.com' } } }
        .not_to change(Invitation, :count)
      expect(response).to have_http_status(:forbidden)
    end

    it 'shows the form again for an invalid email address' do
      sign_in_as admin
      expect { post invitations_path, params: { invitation: { email_address: 'not-an-email' } } }
        .not_to change(Invitation, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'redirects a signed-out visitor to sign-in' do
      admin
      expect { post invitations_path, params: { invitation: { email_address: 'x@example.com' } } }
        .not_to change(Invitation, :count)
      expect(response).to redirect_to(new_session_path)
      get invitations_path
      expect(response).to redirect_to(new_session_path)
    end
  end

  describe 'accepting an invite' do
    let!(:link) do
      sign_in_as admin
      create_invite_link.tap { delete session_path }
    end

    it 'shows the password form' do
      get link
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('new@example.com')
    end

    it "creates one signed-in non-admin user with the invite's email" do
      expect { post link, params: password_params }.to change(User, :count).by(1)
      expect(User.find_by(email_address: 'new@example.com')).to have_attributes(admin: false)
      expect(Invitation.sole.accepted_at).to be_present
      expect(response).to redirect_to(root_path)
      get root_path
      expect(response.body).to include('new@example.com')
    end

    it 'ignores admin and email parameters' do
      post link, params: { user: password_params[:user].merge(admin: true, email_address: 'other@example.com') }
      expect(User.find_by(email_address: 'new@example.com')).to have_attributes(admin: false)
      expect(User.find_by(email_address: 'other@example.com')).to be_nil
    end

    it 'fails the second time' do
      post link, params: password_params
      delete session_path
      expect { post link, params: password_params }.not_to change(User, :count)
      expect(response).to have_http_status(:not_found)
      get link
      expect(response).to have_http_status(:not_found)
    end

    it 'fails after 7 days' do
      travel Invitation::EXPIRES_IN + 1.second
      get link
      expect(response).to have_http_status(:not_found)
      expect { post link, params: password_params }.not_to change(User, :count)
      expect(response).to have_http_status(:not_found)
    end

    it 'fails when another request accepts the invite first' do
      # The other acceptance lands between the before_action and the row lock.
      invitation = Invitation.sole
      allow(Invitation).to receive(:find_by_token).and_return(invitation)
      allow(invitation).to receive(:lock!).and_wrap_original do |original|
        Invitation.where(id: invitation.id).update_all(accepted_at: Time.current)
        original.call
      end
      expect { post link, params: password_params }.not_to change(User, :count)
      expect(response).to have_http_status(:not_found)
    end

    it 'fails for an unknown token' do
      get invitation_acceptance_path('not-a-real-token')
      expect(response).to have_http_status(:not_found)
    end

    it 'keeps the link usable after a bad password' do
      bad = { user: { password: 'one password', password_confirmation: 'another password' } }
      expect { post link, params: bad }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(Invitation.sole).to be_usable
    end
  end
end
