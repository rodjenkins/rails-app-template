# An invitee opens their one-time link and sets a password.
class InvitationAcceptancesController < ApplicationController
  allow_unauthenticated_access
  before_action :set_invitation
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: "Try again later." }

  def show
    @user = User.new(email_address: @invitation.email_address)
  end

  def create
    @user = User.new(params.expect(user: [ :password, :password_confirmation ]))
    @user.email_address = @invitation.email_address

    case accept_invitation
    when :accepted
      start_new_session_for @user
      redirect_to root_path
    when :unusable
      render_invalid
    else
      render :show, status: :unprocessable_content
    end
  end

  private
    def set_invitation
      @invitation = Invitation.find_by_token(params[:token])
      render_invalid unless @invitation&.usable?
    end

    # Locks the invitation row, so the link creates at most one user.
    def accept_invitation
      Invitation.transaction do
        @invitation.lock!
        next :unusable unless @invitation.usable?
        next :invalid unless @user.save

        @invitation.update!(accepted_at: Time.current)
        :accepted
      end
    end

    def render_invalid
      render :invalid, status: :not_found
    end
end
