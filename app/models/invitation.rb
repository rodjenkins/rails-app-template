# An admin's one-time invite link. Only the SHA-256 digest of the token is
# stored; the raw token is shown to the admin once, right after creation.
class Invitation < ApplicationRecord
  EXPIRES_IN = 7.days

  belongs_to :invited_by, class_name: 'User', inverse_of: :invitations

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :token_digest, presence: true, uniqueness: true
  validates :expires_at, presence: true
  # Only the admin's invite form checks this. An account created after the
  # invitation is caught when the invitee accepts it.
  validate :email_address_has_no_account, on: :invite

  before_validation :generate_token, on: :create

  # The raw token, only on the instance that created it.
  attr_reader :token

  def self.digest(token)
    Digest::SHA256.hexdigest(token)
  end

  def self.find_by_token(token)
    find_by(token_digest: digest(token.to_s)) if token.present?
  end

  def accepted?
    accepted_at.present?
  end

  def expired?
    expires_at <= Time.current
  end

  def usable?
    !accepted? && !expired?
  end

  private
    def email_address_has_no_account
      errors.add(:email_address, 'already has an account') if User.exists?(email_address: email_address)
    end

    def generate_token
      @token = SecureRandom.urlsafe_base64(32)
      self.token_digest = self.class.digest(@token)
      self.expires_at = EXPIRES_IN.from_now
    end
end
