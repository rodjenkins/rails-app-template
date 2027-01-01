# Admin-only: create one-time invite links and list past invites.
class InvitationsController < ApplicationController
  before_action :require_admin

  def index
    @invitations = Invitation.includes(:invited_by).order(created_at: :desc)
  end

  def new
    @invitation = Invitation.new
  end

  def create
    @invitation = Current.user.invitations.new(params.expect(invitation: [ :email_address ]))

    if @invitation.save(context: %i[create invite])
      # The raw token is never stored, so this page is the only place the
      # link appears. Keep it out of caches.
      response.headers['Cache-Control'] = 'no-store'
      @invitation_url = invitation_acceptance_url(@invitation.token)
      render :create, status: :created
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    def require_admin
      head :forbidden unless Current.user&.admin?
    end
end
