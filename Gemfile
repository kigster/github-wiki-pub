# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in github-wiki-pub.gemspec
gemspec

group :development, :test do
  gem "rake", "~> 13.0"

  gem "rspec", "~> 3.0"

  gem "relaxed-rubocop", "~> 2.5", require: false
  gem "rubocop", "~> 1.21"

  gem "aruba", "~> 3.0", group: :test
  gem "coverage-badge", "~> 0.1.1", group: :test
  gem "rspec-its", "~> 2.0", group: :test
  gem "simplecov", "~> 1.2", group: :test

  gem "yard", "~> 0.9.45", group: :development

  gem "rubocop-rake", "~> 0.7.1", group: :development
  gem "rubocop-rspec", "~> 3.10", group: :development
end
