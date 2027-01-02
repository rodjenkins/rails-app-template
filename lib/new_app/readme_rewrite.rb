# frozen_string_literal: true

module NewApp
  # Turns the template README into the app's: the display name as title,
  # template-only blocks dropped, app-only blocks (hidden in the template as
  # HTML comments) shown, and the commands pointed at the new environment.
  # Generic <env> notes for later environments stay. The domain is never
  # written here: the README is committed.
  class ReadmeRewrite
    TITLE = "# rails-app-template\n"
    TEMPLATE_ONLY = /^<!-- BEGIN template-only -->\n.*?^<!-- END template-only -->\n\n?/m
    APP_ONLY = /^<!-- BEGIN app-only\n(.*?)^END app-only -->\n/m

    def initialize(answers:)
      @answers = answers
    end

    def call(text)
      raise MissingToken, "README.md no longer starts with #{TITLE.strip.inspect}." unless text.start_with?(TITLE)

      text.sub(TITLE) { "# #{answers.names.display}\n" }
          .gsub(TEMPLATE_ONLY, '')
          .gsub(APP_ONLY) { Regexp.last_match(1).gsub('<env>', env) }
          .gsub('ENV=<env>', "ENV=#{env}")
          .gsub('<app_name>/<env>/', "#{answers.names.kebab}/#{env}/")
    end

    private

    attr_reader :answers

    def env = answers.environment
  end
end
