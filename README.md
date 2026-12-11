# rubocop-flog-flay

Run [Flog](https://github.com/seattlerb/flog) and [Flay](https://github.com/seattlerb/flay) in RuboCop. Both cops use the original gems. They report refactoring opportunities and leave edits to you.

## Install

Use Ruby 4.0 or newer and RuboCop 1.93 or newer in the 1.x series. To try the plugin from a checkout, add this to your application's Gemfile.

```ruby
gem "rubocop-flog-flay", path: "../rubocop-flog-flay", require: false
```

After the first release, use the [Zoobean GitHub Packages registry](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-rubygems-registry) with read access instead.

```ruby
source "https://rubygems.pkg.github.com/zoobean" do
  gem "rubocop-flog-flay", "~> 0.1.0", require: false
end
```

Run `bundle install` and add the plugin to the existing list in `.rubocop.yml`.

```yaml
plugins:
  - rubocop-flog-flay
```

```sh
bundle exec rubocop --only FlogFlay app lib
```

## Defaults

- **FlogFlay/Flog** reports methods above 40. A score of exactly 40 passes. It uses the full score for the comparison and displays one decimal place. The cutoff keeps smaller methods out of routine reviews.
- **FlogFlay/Flay** uses Flay's minimum mass of 16 and conservative pruning. Each match lists its peers, node type and combined mass, including Flay's bonus for identical code. The minimum applies to each subtree before the bonus.

Both cops have `refactor` severity. RuboCop handles file selection, inline disables and exit status. To compare two directories, pass both in the same invocation. A single file or stdin only finds duplicates within that input. Flay also honors `.flayignore` from the working directory. For ERB, install and enable [rubocop-erb](https://github.com/r7kamura/rubocop-erb) alongside this plugin.

See [all defaults](config/default.yml). For example, to review complex class bodies and near-duplicate methods, add the following settings.

```yaml
FlogFlay/Flog:
  Max: 30
  MethodsOnly: false
  Details: true
  Threshold: 60

FlogFlay/Flay:
  MinMass: 12
  Only: defn
  Liberal: true
  Fuzzy: 1
  Diff: true
```

`Threshold` is the cumulative percentage of each file's Flog score to inspect, starting with the most complex entries. The default of 100 checks every entry. Flog assigns no line to code outside methods, so the cop anchors those scores at the first expression. `Details` lists weighted calls.

`Only` takes a Flay node type. `Fuzzy` accepts a number of differences or `true` for one. `Liberal` retains more nested matches. `Diff` includes source in diagnostics and logs. Both cops accept `Timeout` in seconds (10 by default) and `Legacy: true` for RubyParser in place of Prism.

Flay compares targets with the same analysis settings once before RuboCop starts its workers. It uses RuboCop's internal runner hook because individual cops receive only one file. Changes to matches invalidate cached offenses. Run again after autocorrection to compare the updated files.

## Native reports

For project totals and the original output, use the optional RuboCop formatters. Each runs its engine again on the inspected files using the upstream CLI defaults and flags, independently of the cop thresholds and suppressions. Use `-o` to keep reports separate from regular diagnostics.

```sh
FLOG_OPTIONS="--group --all" FLAY_OPTIONS="--summary" \
  bundle exec rubocop --only FlogFlay -f progress \
  -f RuboCop::FlogFlay::FlogReport -o flog.txt \
  -f RuboCop::FlogFlay::FlayReport -o flay.txt app lib
```

Use `bundle exec flog --help` and `bundle exec flay --help` for the complete flag lists. For upstream path expansion such as `@file` and path subtraction, use those executables directly. RuboCop owns the target list when running the plugin.

## Development and releases

Run `bundle install`, then `bundle exec ruby test/plugin_test.rb -n /flay/` for the Flay checks or change the filter to `/flog/` for Flog. Run `bundle exec rubocop` for Omakase style, Minitest, performance, security, complexity and both plugin cops. Use `bundle exec bundle-audit check --update` to check the lockfile for known vulnerabilities.

Run `COVERAGE=true bundle exec ruby test/plugin_test.rb` to measure line and branch coverage across RuboCop processes. Open `coverage/index.html` for the annotated report. CI requires 95% line and 85% branch coverage across all library files. Each run shows the totals in the Actions summary and saves the HTML and JSON reports in the `coverage` artifact.

CI tests Ruby 4.0, runs CodeQL security and quality queries, checks this repository with both cops, builds the gem and loads both cops from a clean install. To release, update the gemspec version and lockfile together, merge the reviewed change and publish a GitHub release tagged `v<version>`. The workflow checks the tag and publishes the verified artifact to Zoobean's GitHub Packages registry.
