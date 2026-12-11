# frozen_string_literal: true

require "simplecov"

# The plugin runs inside each RuboCop CLI, including its parallel workers.
SimpleCov.start do
  root File.expand_path("..", __dir__)
  cover "lib/**/*.rb"
  enable_coverage :branch
  merge_subprocesses true
  command_name "rubocop-#{Process.pid}"
  coverage_path ENV.fetch("RUBOCOP_COVERAGE_DIR")
  finalize_merge false
  print_errors false # RuboCop exits 1 for expected offenses. The parent checks coverage.
end
