# frozen_string_literal: true

module NewApp
  # File changes make new_app reviews, then applies (NewApp::Apply).
  Edit = Data.define(:path, :before, :after)
  Create = Data.define(:path, :content, :mode)
  Rename = Data.define(:from, :to, :before, :after)
end
