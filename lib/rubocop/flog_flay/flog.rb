# frozen_string_literal: true

require "flog"

module RuboCop
  module Cop
    module FlogFlay
      class Flog < Base
        def on_new_investigation
          super
          findings.each { |line, messages| add_offense(processed_source.buffer.line_range(line), message: messages.join(" ")) }
        rescue Timeout::Error, RubyParser::SyntaxError, Racc::ParseError => error
          add_global_offense("Flog could not analyze this file (#{error.message}).", severity: :warning)
        end

        private

        def findings
          flog = analyze
          results = Hash.new { |hash, line| hash[line] = [] }
          flog.each_by_score(flog.threshold) do |name, score, calls|
            next if score <= cop_config["Max"]

            line = start_line(flog.method_locations[name])
            results[line] << score_message(name, score, calls)
          end
          results
        end

        def analyze
          settings = cop_config
          parser = RuboCop::FlogFlay.legacy_parser if settings["Legacy"]
          flog = ::Flog.new(methods: settings["MethodsOnly"], threshold: settings["Threshold"] / 100.0, parser: parser)
          flog.flog_ruby!(processed_source.raw_source, processed_source.path, settings["Timeout"])
          flog.calculate_total_scores
          flog
        end

        def start_line(location)
          # Flog reports path:start-end for methods, and no location for class bodies.
          location ? location.rpartition(":").last.to_i : processed_source.ast.first_line
        end

        def score_message(name, score, calls)
          message = format("%s has a Flog score of %.1f (max %s).", name, score, cop_config["Max"])
          return message unless cop_config["Details"]

          details = calls.sort_by { |_, value| -value }.map { |call, value| format("%s %.1f", call, value) }
          "#{message} #{details.join(", ")}"
        end
      end
    end
  end
end
