FactoryBot.define do
  factory :invitation do
    sequence(:email_address) { |n| "invitee#{n}@example.com" }
    invited_by factory: %i[user admin]
  end
end
