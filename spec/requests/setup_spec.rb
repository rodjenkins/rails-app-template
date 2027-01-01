require 'rails_helper'

RSpec.describe 'First-admin setup' do
  let(:setup_token) { 'test-setup-token' }
  let(:user_params) do
    { email_address: 'first@example.com', password: 'a long password', password_confirmation: 'a long password' }
  end

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('SETUP_TOKEN').and_return(setup_token)
  end

  def submit_setup(token)
    post setup_path, params: { setup_token: token, user: user_params }
  end

  context 'with zero users' do
    it 'sends / to the setup page' do
      get root_path
      expect(response).to redirect_to(new_setup_path)
    end

    it 'links to the setup page from sign-in' do
      get new_session_path
      expect(response.body).to include(new_setup_path)
    end

    it 'shows the setup page' do
      get new_setup_path
      expect(response).to have_http_status(:ok)
    end

    it 'creates a signed-in admin with the correct setup token' do
      expect { submit_setup(setup_token) }.to change(User, :count).by(1)
      expect(User.sole).to have_attributes(email_address: 'first@example.com', admin: true)
      expect(response).to redirect_to(root_path)

      get root_path
      expect(response.body).to include('first@example.com')
    end

    it 'rejects a wrong setup token' do
      expect { submit_setup('wrong-token') }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'rejects a missing setup token' do
      expect { post setup_path, params: { user: user_params } }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'shows the form again when the password confirmation does not match' do
      user_params[:password_confirmation] = 'a different password'
      expect { submit_setup(setup_token) }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'signs no one in after a rejected token' do
      submit_setup('wrong-token')
      get root_path
      expect(response).to redirect_to(new_setup_path)
    end

    it 'ignores admin and other unlisted form parameters' do
      post setup_path, params: { setup_token: setup_token, user: user_params.merge(admin: false, id: 999) }
      expect(User.sole).to have_attributes(admin: true)
      expect(User.sole.id).not_to eq(999)
    end
  end

  context 'when SETUP_TOKEN is unset or empty' do
    [ nil, '' ].each do |value|
      it "rejects every submission (SETUP_TOKEN=#{value.inspect})" do
        allow(ENV).to receive(:[]).with('SETUP_TOKEN').and_return(value)
        expect { submit_setup(value) }.not_to change(User, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  context 'when a user exists' do
    before { create(:user) }

    it 'refuses GET' do
      get new_setup_path
      expect(response).to redirect_to(new_session_path)
    end

    it 'refuses POST even with the correct setup token' do
      expect { submit_setup(setup_token) }.not_to change(User, :count)
      expect(response).to redirect_to(new_session_path)
    end

    it 'sends a signed-out / to sign-in' do
      get root_path
      expect(response).to redirect_to(new_session_path)
    end
  end

  it 'rechecks for users inside the advisory lock' do
    # Another setup wins between the before_action and the lock.
    allow(User).to receive(:exists?).and_return(false, true)
    expect { submit_setup(setup_token) }.not_to change(User, :count)
    expect(response).to redirect_to(new_session_path)
  end
end
