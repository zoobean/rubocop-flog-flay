# frozen_string_literal: true

require "flog_cli"
require "shellwords"

module RuboCop
  module FlogFlay
    class FlogReport < Formatter::BaseFormatter
      def finished(files)
        ::FlogCLI.load_plugins
        settings = ::FlogCLI.parse_options(ENV.fetch("FLOG_OPTIONS", "").shellsplit)
        cli = ::FlogCLI.new(settings)
        process_files(cli, files)
        cli.calculate_total_scores
        cli.report(output)
      end

      private

      def process_files(cli, files)
        if options[:stdin]
          # FlogCLI only reads stdin from $stdin, which RuboCop already consumed.
          cli.instance_variable_get(:@flog).flog_ruby(options[:stdin], files.first, cli.option[:timeout])
        elsif files.any?
          cli.flog(*files)
        end
      end
    end

    class FlayReport < Formatter::BaseFormatter
      def finished(files)
        settings = ::Flay.parse_options(ENV.fetch("FLAY_OPTIONS", "").shellsplit)
        engine = ::Flay.new(settings)
        Cop::FlogFlay::Flay.process_files(engine, files, options[:stdin])
        engine.report(output)
      end
    end
  end
end
