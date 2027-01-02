# frozen_string_literal: true

# make new_app (bin/new-app) and make refresh_aws_key (bin/refresh-aws-key).
# Not part of the running app: config/application.rb keeps it out of the
# autoloader.
module NewApp
  # Stops before anything is written.
  class Refused < StandardError; end
  class Aborted < StandardError; end
  class KeyCheckFailed < StandardError; end
  class MissingToken < StandardError; end
  # A write failed; the working tree was restored.
  class WriteFailed < StandardError; end

  MARKER = '.template-initialized'
end

require_relative 'new_app/names'
require_relative 'new_app/answers'
require_relative 'new_app/operations'
require_relative 'new_app/app_name_rule'
require_relative 'new_app/domain_rule'
require_relative 'new_app/aws_profile_rule'
require_relative 'new_app/region_rule'
require_relative 'new_app/environment_rule'
require_relative 'new_app/taken_constant'
require_relative 'new_app/prompt'
require_relative 'new_app/questionnaire'
require_relative 'new_app/git'
require_relative 'new_app/preflight'
require_relative 'new_app/template_edits'
require_relative 'new_app/environment_files'
require_relative 'new_app/readme_rewrite'
require_relative 'new_app/aws_key_page'
require_relative 'new_app/aws_key_blocks'
require_relative 'new_app/aws_key_inspect'
require_relative 'new_app/aws_key_verify'
require_relative 'new_app/plan'
require_relative 'new_app/unified_diff'
require_relative 'new_app/review'
require_relative 'new_app/credentials'
require_relative 'new_app/apply'
require_relative 'new_app/next_steps'
require_relative 'new_app/command'
require_relative 'new_app/refresh_aws_key'
