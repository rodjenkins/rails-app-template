require "rails_helper"

RSpec.describe User do
  subject { build(:user) }

  it { is_expected.to have_many(:sessions).dependent(:destroy) }
  it { is_expected.to have_many(:invitations).with_foreign_key(:invited_by_id).inverse_of(:invited_by) }
  it { is_expected.to validate_presence_of(:email_address) }
  it { is_expected.to validate_uniqueness_of(:email_address).ignoring_case_sensitivity }
  it { is_expected.to have_secure_password }

  it "is not an admin by default" do
    expect(described_class.new.admin).to be(false)
  end

  it "normalizes the email address" do
    expect(build(:user, email_address: "  Someone@Example.COM ").email_address).to eq("someone@example.com")
  end
end
