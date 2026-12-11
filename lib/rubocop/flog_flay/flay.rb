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
          results = matches || analyze([ path ], processed_source.raw_source)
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
          {
            mass: cop_config["MinMass"],
            liberal: cop_config["Liberal"],
            fuzzy: fuzzy == true ? 1 : fuzzy,
            only: cop_config["Only"]&.to_sym,
            diff: cop_config["Diff"],
            timeout: cop_config["Timeout"],
            parser: cop_config["Legacy"] ? RuboCop::FlogFlay.legacy_parser : ::Flay::NotRubyParser
          }
        end

        private

        def collect_matches(engine)
          results = {}
          engine.analyze(engine.option[:only]).each do |item|
            message = match_message(engine, item)
            item.locations.each do |location|
              lines = results[location.file] ||= {}
              (lines[location.line] ||= []) << message
            end
          end
          results
        end

        def match_message(engine, item)
          kind = item.identical? ? "Identical" : "Similar"
          locations = item.locations.map do |location|
            "#{PathUtil.smart_path(location.file)}:#{location.line}#{" (fuzzy)" if location.fuzzy?}"
          end
          message = "#{kind} #{item.name} (mass#{item.bonus} = #{item.mass}) at #{locations.join(", ")}."
          engine.option[:diff] ? "#{message}\n#{diff(engine, item)}" : message
        end

        def diff(engine, item)
          nodes = engine.hashes.fetch(item.structural_hash).sort_by { |node| [ node.file, node.line ] }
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
        targets = files.group_by { |file| @config_store.for_file(file) }
        flay_groups(targets).each_value do |group|
          matches = group[:cops].first.analyze(group[:paths], @options[:stdin])
          group[:cops].each { |cop| cop.matches = matches }
        end
        super
      end

      def flay_groups(targets)
        groups = {}
        targets.each do |config, paths|
          cops = flay_cops(config)
          next if cops.empty?

          group = groups[cops.first.settings] ||= { cops: [], paths: [] }
          group[:cops].concat(cops)
          group[:paths].concat(paths.select { |file| cops.first.relevant_file?(file) })
        end
        groups
      end

      def flay_cops(config)
        team = @inspection_team_by_config[config] ||= assemble_team(config)
        [ team, standby_team(config) ].flat_map { |t| t.cops.grep(Cop::FlogFlay::Flay) }
      end
    end
  end

  Runner.prepend(FlogFlay::CrossFileMatches)
end
