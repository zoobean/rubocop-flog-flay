# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "rubocop-flog-flay"
  spec.version = "0.1.0"
  spec.summary = "Flog complexity and Flay duplication checks for RuboCop"
  spec.authors = [ "Zoobean" ]
  spec.homepage = "https://github.com/zoobean/rubocop-flog-flay"
  spec.license = "Nonstandard"
  spec.required_ruby_version = ">= 4.0"
  spec.metadata["github_repo"] = "ssh://github.com/zoobean/rubocop-flog-flay"
  spec.metadata["allowed_push_host"] = "https://rubygems.pkg.github.com"
  spec.metadata["default_lint_roller_plugin"] = "RuboCop::FlogFlay::Plugin"
  spec.metadata["rubygems_mfa_required"] = "true"
  spec.files = Dir["lib/**/*.rb", "config/default.yml", "README.md"]

  spec.add_dependency("flay", "~> 2.14.5")
  spec.add_dependency("flog", "~> 4.10.0")
  spec.add_dependency("lint_roller", "~> 1.1")
  spec.add_dependency("rubocop", "~> 1.93")
  spec.add_dependency("ruby2ruby", "~> 2.6")
  spec.add_dependency("ruby_parser", "~> 3.22")
end
