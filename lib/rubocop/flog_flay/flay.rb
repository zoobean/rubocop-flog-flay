# frozen_string_literal: true

require "flay"

module RuboCop
  module Cop
    module FlogFlay
      class Flay < Base
        attr_accessor :matches

        class << self
          def support_multiple_source?
            true
          end

          def process_files(engine, files, stdin)
            extensions = ::Flay.load_plugins
            paths = PathExpander.new([], nil).filter_files(files, ::Flay::DEFAULT_IGNORE)
            paths.sort.each do |path|
              if !stdin && extensions.include?(File.extname(path).delete_prefix("."))
                engine.process(path)
              else
                process_ruby(engine, path, stdin || File.binread(path))
              end
            end
          end

          private

          def process_ruby(engine, path, source)
            source = ::Flay::Erubi.new(source).src if path.end_with?(".erb")
            tree = engine.option[:parser].new.process(source, path, engine.option[:timeout])
            engine.process_sexp(tree) if tree
          rescue RubyParser::SyntaxError, Racc::ParseError
            # RuboCop reports invalid Ruby through Lint/Syntax.
            nil
          rescue Timeout::Error
            raise Error, "Flay timed out parsing #{path}"
          end
        end

        def external_dependency_checksum
          Digest::SHA256.hexdigest(Marshal.dump(matches)) if matches
        end

        def on_new_investigation
          super
          path = processed_source.path
          results = matches || analyze([path], processed_source.raw_source)
          results.fetch(path, {}).each do |line, messages|
            add_offense(processed_source.buffer.line_range(line), message: messages.join("\n"))
          end
        end

        def analyze(files, stdin)
          engine = ::Flay.new(settings)
          self.class.process_files(engine, files, stdin)
          collect_matches(engine)
        end

        def settings
          fuzzy = cop_config["Fuzzy"]
          options = {
            mass: cop_config["MinMass"],
            liberal: cop_config["Liberal"],
            fuzzy: fuzzy == true ? 1 : fuzzy,
            only: cop_config["Only"]&.to_sym,
            diff: cop_config["Diff"],
            timeout: cop_config["Timeout"],
          }
          if cop_config["Legacy"]
            require "ruby_parser"
            options[:parser] = RubyParser
          end
          options
        end

        private

        def collect_matches(engine)
          results = {}
          engine.analyze(engine.option[:only]).each do |item|
            message = match_message(item)
            message += "\n#{diff(engine, item)}" if engine.option[:diff]
            item.locations.each do |location|
              lines = results[location.file] ||= {}
              (lines[location.line] ||= []) << message
            end
          end
          results
        end

        def match_message(item)
          kind = item.identical? ? "Identical" : "Similar"
          locations = item.locations.map do |location|
            "#{PathUtil.smart_path(location.file)}:#{location.line}#{" (fuzzy)" if location.fuzzy?}"
          end
          "#{kind} #{item.name} (mass#{item.bonus} = #{item.mass}) at #{locations.join(", ")}."
        end

        def diff(engine, item)
          nodes = engine.hashes.fetch(item.structural_hash).sort_by { |node| [node.file, node.line] }
          engine.n_way_diff(*nodes.map { |node| engine.sexp_to_rb(node) })
        end
      end
    end
  end

  module FlogFlay
    # RuboCop dispatches cops one file at a time. Compare the actual targets once
    # before it forks workers, and give the cache team the same results.
    module CrossFileMatches
      private

      def inspect_files(files)
        flay_groups(files).each_value do |group|
          matches = group[:cops].first.analyze(group[:paths], @options[:stdin])
          group[:cops].each { |cop| cop.matches = matches }
        end
        super
      end

      def flay_groups(files)
        groups = {}
        files.group_by { |file| @config_store.for_file(file) }.each do |config, paths|
          team = @inspection_team_by_config[config] ||= assemble_team(config)
          cop = team.cops.grep(Cop::FlogFlay::Flay).first
          next unless cop

          group = groups[cop.settings] ||= { cops: [], paths: [] }
          group[:cops] << cop
          group[:cops].concat(standby_team(config).cops.grep(Cop::FlogFlay::Flay))
          group[:paths].concat(paths.select { |file| cop.relevant_file?(file) })
        end
        groups
      end
    end
  end

  Runner.prepend(FlogFlay::CrossFileMatches)
end
