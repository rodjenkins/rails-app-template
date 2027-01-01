class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :invitations, foreign_key: :invited_by_id, inverse_of: :invited_by, dependent: :restrict_with_exception

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
end
