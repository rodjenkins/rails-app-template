require "rails_helper"

RSpec.describe "Sessions and app-wide auth" do
  let(:user) { create(:user) }

  it "signs in with the right password" do
    sign_in_as user
    expect(response).to redirect_to(root_path)
    get root_path
    expect(response).to have_http_status(:ok)
  end

  it "refuses a wrong password" do
    post session_path, params: { email_address: user.email_address, password: "wrong" }
    expect(response).to redirect_to(new_session_path)
    get root_path
    expect(response).to redirect_to(new_session_path)
  end

  it "signs out" do
    sign_in_as user
    delete session_path
    expect(response).to redirect_to(new_session_path)
    get root_path
    expect(response).to redirect_to(new_session_path)
  end

  it "redirects an unauthenticated / to sign-in once a user exists" do
    user
    get root_path
    expect(response).to redirect_to(new_session_path)
  end

  it "does not link sign-in to setup once a user exists" do
    user
    get new_session_path
    expect(response.body).not_to include(new_setup_path)
  end

  it "answers /up with 200" do
    get rails_health_check_path
    expect(response).to have_http_status(:ok)
  end

  it "has no password-reset routes or link" do
    paths = Rails.application.routes.routes.map { |route| route.path.spec.to_s }
    expect(paths.grep(/password/)).to be_empty
    get new_session_path
    expect(response.body).not_to match(/forgot/i)
  end

  it "does not load Action Mailer, so no mail can be sent" do
    expect(defined?(ActionMailer)).to be_nil
    expect(Rails.application.config).not_to respond_to(:action_mailer)
  end
end
