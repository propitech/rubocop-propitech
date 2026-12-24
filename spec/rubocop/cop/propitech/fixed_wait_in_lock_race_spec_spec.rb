# frozen_string_literal: true

require "spec_helper"
require "rubocop/propitech/plugin"

RSpec.describe RuboCop::Cop::Propitech::FixedWaitInLockRaceSpec, :config do
  let(:shipped) do
    default = YAML.load_file(File.expand_path("../../../../config/default.yml", __dir__))
    default.fetch("Propitech/FixedWaitInLockRaceSpec")
  end
  let(:cop_config) { shipped.slice("Include") }

  def offense_count(source, path = "spec/a_spec.rb")
    inspect_source(source, path).size
  end

  def in_lock_race_group(code)
    <<~RUBY
      RSpec.describe "a race", :lock_race do
        it "races" do
          #{code}
        end
      end
    RUBY
  end

  it "names the LockRaces methods to use for a join" do
    expect_offense(<<~RUBY, "spec/a_spec.rb")
      RSpec.describe "a race", :lock_race do
        it "waits" do
          run.join(5)
          ^^^^^^^^^^^ A loaded machine can outlast a fixed `join`. Use the `LockRaces` helper `join_unless_blocked` for a run that must not block, `wait_for_a_backend_to_block` for one that must, and `join` or `value` with no number to wait for a run to end.
        end
      end
    RUBY
  end

  it "names the LockRaces method to use for a pop" do
    expect_offense(<<~RUBY, "spec/a_spec.rb")
      RSpec.describe "a race", :lock_race do
        it "waits" do
          held.pop(timeout: 10)
          ^^^^^^^^^^^^^^^^^^^^^ A loaded machine can outlast a fixed `pop(timeout:)`. Poll with `pop(timeout: LockRaces::POLL_SECONDS)` until the proc from `after_the_watched_limit` returns true.
        end
      end
    RUBY
  end

  ["run.join(5)", "run.join(0.5)", "run.join(0)", "cancel&.join(10)", "join(5)",
   "queue.pop(timeout: 5)", "queue.pop(timeout: 0.5)", "queue.pop(timeout: 0)",
   "queue.pop(true, timeout: 5)", "queue&.pop(timeout: 5)", "pop(timeout: 5)"].each do |wait|
    it "flags #{wait}" do
      expect(offense_count(in_lock_race_group(wait))).to eq(1)
    end
  end

  ["run.join", "run.join(nil)", "run.value", "names.join(\", \")",
   "run.join(LIMIT)", "run.join(@limit)", "limit = 5; run.join(limit)", "run.join(limit_for(run))",
   "run.join(LockRaces::LIVE_RUN_LIMIT_SECONDS + 30)", "run.join(5 * 60)", "run.join(5.seconds)",
   "queue.pop", "queue.pop(true)", "queue.pop(5)", "queue.pop(timeout: nil)",
   "queue.pop(timeout: LIMIT)", "queue.pop(timeout: @limit)", "limit = 5; queue.pop(timeout: limit)",
   "queue.pop(timeout: limit_for(queue))", "queue.pop(timeout: LockRaces::LIVE_RUN_LIMIT_SECONDS + 30)",
   "queue.pop(timeout: 5 * 60)", "queue.pop(timeout: 5.seconds)"].each do |wait|
    it "passes #{wait}" do
      expect(offense_count(in_lock_race_group(wait))).to eq(0)
    end
  end

  ['RSpec.describe "a race", :lock_race',
   'RSpec.describe "a race", lock_race: true',
   "RSpec.describe Undo, :active_job, :lock_race, :versioning",
   "RSpec.describe Undo, :lock_race, freeze_time: Time.utc(2026, 11, 4)",
   "RSpec.describe Undo, :open_day, type: :system, lock_race: true",
   '::RSpec.describe "a race", :lock_race',
   'describe "a race", :lock_race',
   'context "a race", :lock_race',
   'context "a race", lock_race: true'].each do |group|
    it "flags a wait in the group opened by #{group}" do
      expect(offense_count("#{group} do\n  run.join(5)\nend\n")).to eq(1)
    end
  end

  ['RSpec.describe "a race"',
   'RSpec.describe "a race", lock_race: false',
   'RSpec.describe "a race", :lock_races',
   "RSpec.describe :lock_race",
   'Other.describe "a race", :lock_race',
   'it "races", :lock_race'].each do |group|
    it "passes a wait in the block opened by #{group}" do
      expect(offense_count("#{group} do\n  run.join(5)\nend\n")).to eq(0)
    end
  end

  it "flags a wait in a tagged group nested in an untagged one, at any depth" do
    expect_offense(<<~RUBY, "spec/a_spec.rb")
      RSpec.describe Undo do
        context "racing", :lock_race do
          before { run.join(5) }
                   ^^^^^^^^^^^ #{described_class::MSG_JOIN}

          describe "twice" do
            it "waits" do
              run.join(5)
              ^^^^^^^^^^^ #{described_class::MSG_JOIN}
            end
          end

          def release(cancel)
            cancel&.join(10)
            ^^^^^^^^^^^^^^^^ #{described_class::MSG_JOIN}
          end
        end
      end
    RUBY
  end

  it "flags only the tagged group's wait beside an untagged sibling and a top-level helper" do
    expect_offense(<<~RUBY, "spec/a_spec.rb")
      def release(run)
        run.join(5)
      end

      RSpec.describe Undo do
        context "racing", :lock_race do
          it "waits" do
            run.join(5)
            ^^^^^^^^^^^ #{described_class::MSG_JOIN}
          end
        end

        context "alone" do
          it "waits" do
            run.join(5)
          end
        end
      end
    RUBY
  end

  it "passes a file with no group tagged :lock_race" do
    expect_no_offenses(<<~RUBY, "spec/a_spec.rb")
      def release(run)
        run.join(5)
      end

      RSpec.describe Undo do
        it "waits" do
          run.join(5)
          queue.pop(timeout: 10)
        end
      end
    RUBY
  end

  it "inspects a spec in a pack" do
    path = "packs/scheduling/spec/business_logic/a_spec.rb"
    expect(offense_count(in_lock_race_group("run.join(5)"), path)).to eq(1)
  end

  it "leaves a file outside the spec folders alone" do
    expect(offense_count(in_lock_race_group("run.join(5)"), "app/models/a.rb")).to eq(0)
  end

  it "ships disabled, scoped to the specs of the app and of its packs" do
    expect(shipped).to include("Enabled" => false, "Include" => ["spec/**/*", "packs/*/spec/**/*"])
  end
end
