# frozen_string_literal: true

require "rubocop"
require "lint_roller"
require_relative "rubocop/flog_flay/flog"
require_relative "rubocop/flog_flay/flay"
require_relative "rubocop/flog_flay/reports"

module RuboCop
  module FlogFlay
    def self.legacy_parser
      require "ruby_parser"
      RubyParser
    end

    class Plugin < LintRoller::Plugin
      def about
        spec = Gem.loaded_specs.fetch("rubocop-flog-flay")
        LintRoller::About.new(
          name: spec.name,
          version: spec.version.to_s,
          homepage: spec.homepage,
          description: spec.summary,
        )
      end

      def supported?(context)
        context.engine == :rubocop
      end

      def rules(_context)
        LintRoller::Rules.new(
          type: :path,
          config_format: :rubocop,
          value: Pathname.new(__dir__).join("../config/default.yml"),
        )
      end
    end
  end
end
