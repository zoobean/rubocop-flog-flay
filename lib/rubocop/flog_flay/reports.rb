# frozen_string_literal: true

require "flog_cli"
require "shellwords"

module RuboCop
  module FlogFlay
    class FlogReport < Formatter::BaseFormatter
      def finished(files)
        ::FlogCLI.load_plugins
        settings = ::FlogCLI.parse_options(Shellwords.split(ENV.fetch("FLOG_OPTIONS", "")))
        cli = ::FlogCLI.new(settings)
        if options[:stdin]
          # FlogCLI only reads stdin from $stdin, which RuboCop already consumed.
          cli.instance_variable_get(:@flog).flog_ruby(options[:stdin], files.first, settings[:timeout])
        elsif files.any?
          cli.flog(*files)
        end
        cli.calculate_total_scores
        cli.report(output)
      end
    end

    class FlayReport < Formatter::BaseFormatter
      def finished(files)
        settings = ::Flay.parse_options(Shellwords.split(ENV.fetch("FLAY_OPTIONS", "")))
        engine = ::Flay.new(settings)
        Cop::FlogFlay::Flay.process_files(engine, files, options[:stdin])
        engine.report(output)
      end
    end
  end
end
