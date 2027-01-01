class HomeController < ApplicationController
  # Runs before require_authentication: a fresh app has no one to sign in.
  prepend_before_action :redirect_to_setup, if: -> { User.none? }

  def show
  end

  private
    def redirect_to_setup
      redirect_to new_setup_path
    end
end
