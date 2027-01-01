# First sign-up on an empty database claims admin, and only with the app's
# SETUP_TOKEN. Once any user exists, sign-up is closed for good.
class SetupsController < ApplicationController
  # Any fixed number; it only has to be the same for every request.
  ADVISORY_LOCK_KEY = 479_001

  allow_unauthenticated_access
  before_action :redirect_if_set_up
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_setup_path, alert: "Try again later." }

  def new
    @user = User.new
  end

  def create
    @user = User.new(params.expect(user: [ :email_address, :password, :password_confirmation ]))
    @user.admin = true

    unless valid_setup_token?
      @user.errors.add(:base, "The setup token is not valid.")
      return render :new, status: :unprocessable_content
    end

    if create_first_admin
      start_new_session_for @user
      redirect_to root_path
    elsif User.exists?
      redirect_to new_session_path, alert: "This app is already set up. Sign in."
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    def redirect_if_set_up
      redirect_to new_session_path, alert: "This app is already set up. Sign in." if User.exists?
    end

    def valid_setup_token?
      expected = ENV["SETUP_TOKEN"].to_s
      given = params[:setup_token].to_s
      expected.present? && given.present? && ActiveSupport::SecurityUtils.secure_compare(given, expected)
    end

    # Serializes concurrent setups and rechecks inside the lock, so two
    # simultaneous submissions can't create two admins.
    def create_first_admin
      User.transaction do
        User.connection.execute("SELECT pg_advisory_xact_lock(#{ADVISORY_LOCK_KEY})")
        next false if User.exists?

        @user.save
      end
    end
end
