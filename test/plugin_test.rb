# frozen_string_literal: true

require "minitest/autorun"
require "json"
require "open3"
require "tmpdir"
require "flog"

class PluginTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry(@dir)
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

  private

  def write(path, contents)
    File.write(File.join(@dir, path), contents)
  end

  def inspect_code(config, *args, stdin: "")
    write(".rubocop.yml", "plugins: [rubocop-flog-flay]\nAllCops:\n  NewCops: enable\n#{config}\n")
    command = [RbConfig.ruby, Gem.bin_path("rubocop", "rubocop"), "--format", "json", "--cache-root", @dir, "--only", "FlogFlay"]
    out, err, status = Open3.capture3(*command, *args, chdir: @dir, stdin_data: stdin)
    assert_includes([0, 1], status.exitstatus, err)
    assert_empty(err)
    JSON.parse(out).fetch("files").flat_map { |file| file.fetch("offenses") }
  end
end
