# frozen_string_literal: true

module NewApp
  # True when a CamelCase app name would clash with a top-level constant:
  # one already loaded (Ruby, Rails and the Gemfile's gems, once
  # config/application.rb is required) or one of the app's own classes.
  class TakenConstant
    def initialize(root:)
      @root = root
    end

    def call(name)
      Object.const_defined?(name, false) || app_constants.include?(name)
    end

    private

    attr_reader :root

    def app_constants
      @app_constants ||= Dir.glob('app/**/*.rb', base: root).map { |file| Names.new(snake: File.basename(file, '.rb')).camel }
    end
  end
end
