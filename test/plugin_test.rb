# frozen_string_literal: true

require "minitest/autorun"
require "json"
require "open3"
require "tmpdir"
require "flog"
require "flay"

if ENV["COVERAGE"] == "true"
  results = Dir.mktmpdir
  ENV["RUBOCOP_COVERAGE_DIR"] = results
  Minitest.after_run do
    require "simplecov"
    SimpleCov.collate([ File.join(results, ".resultset.json") ]) do
      cover "lib/**/*.rb"
      enable_coverage :branch
      formats :html, :json
      coverage :line, minimum: 95
      coverage :branch, minimum: 85
    end
  ensure
    FileUtils.remove_entry(results)
  end
end

class PluginTest < Minitest::Test
  def setup
    @dir = File.realpath(Dir.mktmpdir)
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  private

  def upstream_match
    engine = Flay.new(mass: 4)
    engine.process(*Dir[File.join(@dir, "*.rb")])
    engine.analyze.fetch(0)
  end

  def write(path, contents)
    File.write(File.join(@dir, path), contents)
  end

  def inspect_code(config, *args, stdin: "", env: {})
    write(".rubocop.yml", "plugins: [rubocop-flog-flay]\nAllCops:\n  TargetRubyVersion: 4.0\n  NewCops: enable\n#{config}\n")
    command = [ RbConfig.ruby ]
    command << "-r#{__dir__}/cli_coverage" if ENV["RUBOCOP_COVERAGE_DIR"]
    command += [ Gem.bin_path("rubocop", "rubocop"), "--format", "json", "--cache-root", @dir, "--only", "FlogFlay" ]
    out, err, status = Open3.capture3(env, *command, *args, chdir: @dir, stdin_data: stdin)

    assert_includes([ 0, 1 ], status.exitstatus, err)
    assert_empty(err)
    JSON.parse(out).fetch("files").flat_map { |file| file.fetch("offenses") }
  end
end

class FlogTest < PluginTest
  def test_default_flog_limit
    source = "def compute; #{"step; " * 40}end"

    assert_empty(inspect_code("", "--stdin", "work.rb", stdin: source))
    result = inspect_code("", "--stdin", "work.rb", stdin: source.sub("end", "step; end")).fetch(0)

    assert_equal("FlogFlay/Flog", result["cop_name"])
    assert_includes(result["message"], "41.0 (max 40)")
  end

  def test_invalid_source_is_reported_by_rubocop
    results = inspect_code("", "--stdin", "invalid.rb", stdin: "def broken(")

    assert_equal([ "Lint/Syntax" ], results.map { |item| item["cop_name"] }.uniq)
  end

  def test_native_flog_report_uses_unsaved_source
    inspect_code("", "-f", "RuboCop::FlogFlay::FlogReport", "-o", "report.txt", "--stdin", "new.rb",
      stdin: "def fresh; step; end")

    assert_includes(File.read(File.join(@dir, "report.txt")), "main#fresh")
  end

  def test_flog_uses_upstream_score_and_line_for_stdin
    source = "class Cart\n  def self.total(xs)\n    xs.inject(0) { |sum, x| sum + x.price if x.active? }\n  end\nend"
    flog = Flog.new
    flog.flog_ruby!(source)
    flog.calculate_total_scores
    score = flog.totals.fetch("Cart::total")
    config = "FlogFlay/Flog:\n  Max: 0\n  Details: true"
    offense = inspect_code(config, "--stdin", "cart.rb", stdin: source).fetch(0)

    assert_equal(2, offense.dig("location", "line"))
    assert_includes(offense["message"], format("Cart::total has a Flog score of %.1f", score))
    assert_includes(offense["message"], "inject")
  end

  def test_flog_max_is_inclusive_and_ignores_top_level_calls
    source = "run; run; def work; run; end"

    assert_empty(inspect_code("FlogFlay/Flog:\n  Max: 1.1", "--stdin", "work.rb", stdin: source))
    config = "FlogFlay/Flog:\n  Max: 0\n  MethodsOnly: false\n  Threshold: 50\n  Legacy: true"
    message = inspect_code(config, "--stdin", "work.rb", stdin: source).first.fetch("message")

    assert_includes(message, "#none")
    refute_includes(message, "#work")
  end

  def test_native_reports_use_upstream_flags_and_output_paths
    write("a.rb", "class A; def foo(x); x + 1; end; end")
    write("b.rb", "class B; def bar(y); y + 2; end; end")
    inspect_code("", "-f", "RuboCop::FlogFlay::FlogReport", "-o", "flog.txt",
      "-f", "RuboCop::FlogFlay::FlayReport", "-o", "flay.txt", "a.rb", "b.rb",
      env: { "FLOG_OPTIONS" => "--group --all", "FLAY_OPTIONS" => "--summary -m4" })

    assert_includes(File.read(File.join(@dir, "flog.txt")), "A total")
    assert_includes(File.read(File.join(@dir, "flay.txt")), "Total score (lower is better) = 10")
  end
end

class FlayTest < PluginTest
  def test_default_flay_minimum_mass
    source = "def foo; #{"a; " * 14}end\ndef bar; #{"b; " * 14}end"
    results = inspect_code("", "--stdin", "work.rb", stdin: source)

    assert_equal([ "FlogFlay/Flay" ] * 2, results.map { |item| item["cop_name"] })
    assert_includes(results.first["message"], "mass = 32")
    assert_empty(inspect_code("", "--stdin", "work.rb", stdin: source.sub("a; ", "")))
  end

  def test_inline_suppression_leaves_the_other_location_visible
    source = "def foo(x); x + 1; end # rubocop:disable FlogFlay/Flay\ndef bar(y); y + 2; end"
    results = inspect_code("FlogFlay/Flay:\n  MinMass: 4\n  Legacy: true", "--stdin", "x.rb", stdin: source)

    assert_equal([ 2 ], results.map { |item| item.dig("location", "line") })
  end

  def test_flay_matches_upstream_across_parallel_workers
    write("a.rb", "class A\n  def foo(x); x + 1; end\nend")
    write("b.rb", "class B\n  def bar(y); y + 2; end\nend")
    match = upstream_match
    config = "FlogFlay/Flay:\n  MinMass: 4\n  Diff: true"
    offenses = inspect_code(config, "--parallel", "a.rb", "b.rb")

    assert_equal(match.locations.map(&:line), offenses.map { |item| item.dig("location", "line") })
    message = offenses.first.fetch("message")

    assert_includes(message, "Similar #{match.name} (mass = #{match.mass}) at a.rb:2, b.rb:2")
    assert_includes(message, "B: def bar(y)")
  end

  def test_flay_invalidates_cached_peers
    write("a.rb", "class A; def foo(x); x + 1; end; end")
    write("b.rb", "class B; def bar(y); y + 2; end; end")
    config = "FlogFlay/Flay:\n  MinMass: 4"

    assert_equal(2, inspect_code(config, "--parallel", "a.rb", "b.rb").size)
    write("b.rb", "class B; end")

    assert_empty(inspect_code(config, "--parallel", "a.rb", "b.rb"))
  end

  def test_flay_respects_targets_ignore_file_and_cop_exclusions
    [ "a.rb", "b.rb", "c.rb" ].each { |path| write(path, "class A; def foo(x); x + 1; end; end") }
    config = "FlogFlay/Flay:\n  MinMass: 4\n  Exclude: ['c.rb']"

    assert_empty(inspect_code(config, "a.rb"))
    write(".flayignore", "b.rb")

    assert_empty(inspect_code(config, "."))
    write(".flayignore", "")
    messages = inspect_code(config, ".").map { |offense| offense["message"] }

    assert_equal([ "Identical defn (mass*2 = 20) at a.rb:1, b.rb:1." ] * 2, messages)
  end

  def test_flay_fuzzy_matches_in_unsaved_code
    source = "def foo(x); extra; x + 1; end\ndef bar(y); y + 2; end"
    config = "FlogFlay/Flay:\n  MinMass: 4\n  Liberal: true\n  Only: defn"

    assert_empty(inspect_code(config, "--stdin", "x.rb", stdin: source))
    results = inspect_code("#{config}\n  Fuzzy: true", "--stdin", "x.rb", stdin: source)

    assert_equal(2, results.length)
    assert_includes(results.first["message"], "x.rb:1 (fuzzy), x.rb:2")
  end

  def test_disabled_flay_does_not_scan_duplicate_files
    write("a.rb", "class A; def foo(x); x + 1; end; end")
    write("b.rb", "class B; def bar(y); y + 2; end; end")
    config = "FlogFlay/Flay:\n  Enabled: false\n  MinMass: 4"

    assert_empty(inspect_code(config, "."))
  end

  def test_unsaved_erb_template
    source = "<%= some(x + 1) %>\n<%= more(y + 2) %>"
    results = inspect_code("FlogFlay/Flay:\n  MinMass: 4", "--plugin", "rubocop-erb", "--stdin", "x.erb", stdin: source)

    assert_equal([ 1, 2 ], results.map { |item| item.dig("location", "line") })
  end

  def test_erb_uses_flays_template_handler
    write("a.erb", "<%= some(x + 1) %>")
    write("b.erb", "<%= more(y + 2) %>")
    results = inspect_code("FlogFlay/Flay:\n  MinMass: 4", "--plugin", "rubocop-erb", "a.erb", "b.erb")

    assert_equal(2, results.size)
    assert_includes(results.first.fetch("message"), "Similar attrasgn (mass = 12)")
  end
end
