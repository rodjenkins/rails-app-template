require "rails_helper"

RSpec.describe "Signing in" do
  it "works through the form with sign_in_as" do
    user = create(:user)
    sign_in_as user
    expect(page).to have_text("You are signed in as #{user.email_address}")
  end

  it "shows the invitations link to an admin only" do
    sign_in_as create(:user, :admin)
    expect(page).to have_link("Invitations")
    click_on "Sign out"
    sign_in_as create(:user)
    expect(page).to have_no_link("Invitations")
  end
end
