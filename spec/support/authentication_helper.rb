# sign_in_as(user) for request and system specs. It signs in through the
# real sign-in form, so the user needs its plain password in memory (users
# built by the :user factory have it).
module AuthenticationHelper
  module Request
    def sign_in_as(user)
      post session_path, params: { email_address: user.email_address, password: user.password }
    end
  end

  module System
    def sign_in_as(user)
      visit new_session_path
      fill_in 'email_address', with: user.email_address
      fill_in 'password', with: user.password
      click_on 'Sign in'
    end
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelper::Request, type: :request
  config.include AuthenticationHelper::System, type: :system
end
