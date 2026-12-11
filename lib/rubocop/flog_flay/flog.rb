# frozen_string_literal: true

require "flog"

module RuboCop
  module Cop
    module FlogFlay
      class Flog < Base
        def on_new_investigation
          super
          flog = analyze
          findings = Hash.new { |hash, line| hash[line] = [] }
          flog.each_by_score(flog.threshold) do |name, score, calls|
            next if score <= cop_config["Max"]

            line = start_line(flog.method_locations[name])
            findings[line] << score_message(name, score, calls)
          end
          findings.each { |line, messages| add_offense(processed_source.buffer.line_range(line), message: messages.join(" ")) }
        rescue Timeout::Error, RubyParser::SyntaxError, Racc::ParseError => error
          add_global_offense("Flog could not analyze this file (#{error.message}).", severity: :warning)
        end

        private

        def analyze
          options = { methods: cop_config["MethodsOnly"], threshold: cop_config["Threshold"] / 100.0 }
          if cop_config["Legacy"]
            require "ruby_parser"
            options[:parser] = RubyParser
          end

          flog = ::Flog.new(options)
          flog.flog_ruby!(processed_source.raw_source, processed_source.path, cop_config["Timeout"])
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
