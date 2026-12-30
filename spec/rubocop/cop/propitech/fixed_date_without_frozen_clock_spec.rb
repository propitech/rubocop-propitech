# frozen_string_literal: true

require "spec_helper"
require "rubocop/propitech/plugin"

RSpec.describe RuboCop::Cop::Propitech::FixedDateWithoutFrozenClock, :config do
  let(:cop_config) do
    { "FreezingMetadata" => %w[freeze_time], "FreezingSharedContexts" => [], "RealClockMetadata" => "real_clock" }
  end

  def message(tag: "real_clock")
    format(described_class::MSG, tag: tag)
  end

  def tag_message
    format(described_class::TAG_MSG, tag: "real_clock")
  end

  it "says why the example fails and to give the clock a fixed time" do
    expect(message).to include("passes until that date passes", "every pull request", "fixed time",
                               "freeze_time: Time.zone.local(...)", "travel_to(Time.zone.local(...))",
                               "without a block", "before", "bare `:freeze_time`", "`freeze_time: true`",
                               "never compared with now", "`real_clock: \"<reason>\"`")
    expect(message).not_to include("rubocop:disable")
  end

  describe "fixed dates in a group that does not freeze the clock" do
    it "flags a date or time built from integer literals" do
      expect_offense(<<~RUBY)
        it "lists the sessions" do
          Date.new(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^^ #{message}
          Time.zone.local(2026, 11, 3, 10)
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Time.utc(2027, 1, 13, 17, 30)
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Time.new(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^^ #{message}
          ::Time.local(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Time.gm(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^ #{message}
          Time.mktime(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Date.civil(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          DateTime.new(2026, 11, 3, 10)
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a date whose first argument is a literal year and whose other parts are not" do
      expect_offense(<<~RUBY)
        it "lists the sessions" do
          Date.new(2026, 11, day)
          ^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a parsed string that holds a year" do
      expect_offense(<<~RUBY)
        it "lists the sessions" do
          Time.zone.parse("2026-11-03 10:00")
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Date.parse("3 Nov 2026")
          ^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Time.iso8601("2026-11-03T10:00:00Z")
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Date.strptime("03/11/2026", "%d/%m/%Y")
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          DateTime.parse("2026-11-03")
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a string with a year turned into a date or time" do
      expect_offense(<<~RUBY)
        it "lists the sessions" do
          "2026-11-03".to_date
          ^^^^^^^^^^^^^^^^^^^^ #{message}
          "2026-11-03 10:00".in_time_zone
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          "2026-11-03 10:00".to_time
          ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a time built from an epoch literal" do
      expect_offense(<<~RUBY)
        it "lists the sessions" do
          Time.at(1_793_000_000)
          ^^^^^^^^^^^^^^^^^^^^^^ #{message}
          Time.zone.at(1_793_000_000.5)
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a fixed date in a let, a hook, a helper method and a nested group" do
      expect_offense(<<~RUBY)
        RSpec.describe Invoice do
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
          before { create(:invoice, due_on: Date.new(2026, 12, 1)) }
                                            ^^^^^^^^^^^^^^^^^^^^^ #{message}

          def due_on_date
            Date.new(2026, 12, 1)
            ^^^^^^^^^^^^^^^^^^^^^ #{message}
          end

          context "when it is overdue" do
            it "shows it" do
              expect(invoice.due_on).to eq(Date.new(2026, 12, 1))
                                           ^^^^^^^^^^^^^^^^^^^^^ #{message}
            end
          end
        end
      RUBY
    end

    it "flags a fixed date in a shared example group that does not freeze the clock itself" do
      expect_offense(<<~RUBY)
        shared_examples "an overdue invoice" do
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a fixed date in a group tagged :open_day, whose day moves with the real date" do
      expect_offense(<<~RUBY)
        describe "Sessions", :open_day do
          it "lists them" do
            create(:occurrence, starts_at: Time.zone.local(2026, 11, 3, 10))
                                           ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          end
        end
      RUBY
    end

    it "flags a group whose freezing metadata is false or nil" do
      expect_offense(<<~RUBY)
        context "Sessions", freeze_time: false do
          let(:on) { Date.new(2026, 11, 3) }
                     ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
        context "Sessions", freeze_time: nil do
          let(:on) { Date.new(2026, 11, 3) }
                     ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a date outside a travel_to block in the same example" do
      expect_offense(<<~RUBY)
        it "closes the window" do
          session = create(:occurrence, starts_at: Time.utc(2027, 1, 13, 18))
                                                   ^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
          travel_to(session.starts_at) { expect(session).to be_closed }
          expect(Date.new(2027, 1, 13)).to be_past
                 ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a group whose only freezing hook sits in a sibling group" do
      expect_offense(<<~RUBY)
        describe "Invoices" do
          context "when frozen" do
            before { travel_to(Time.zone.local(2026, 11, 2)) }
          end

          context "when not" do
            let(:due_on) { Date.new(2026, 12, 1) }
                           ^^^^^^^^^^^^^^^^^^^^^ #{message}
          end
        end
      RUBY
    end

    it "flags a group that includes a shared context not named in FreezingSharedContexts" do
      expect_offense(<<~RUBY)
        describe "Invoices" do
          include_context "with a frozen clock"
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a before_all or let_it_be in a group that does not freeze the clock" do
      expect_offense(<<~RUBY)
        describe "Invoices" do
          let_it_be(:invoice) { create(:invoice, due_on: Date.new(2026, 12, 1)) }
                                                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
          before_all { create(:invoice, due_on: Date.new(2026, 12, 1)) }
                                                ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end
  end

  describe "dates the cop leaves alone" do
    it "ignores a string with no year, which is read against today" do
      expect_no_offenses(<<~RUBY)
        it "opens at nine" do
          Time.zone.parse("9:00")
          Date.parse("Nov 3")
          "10:30".to_time
        end
      RUBY
    end

    it "ignores a date built from a variable or the clock" do
      expect_no_offenses(<<~RUBY)
        it "lists the sessions" do
          Date.new(year, 11, 3)
          Time.zone.local(Date.current.year, 1, 1)
          Time.zone.parse(starts_on)
          Time.new
          Time.zone.parse("2026-\#{month}-03")
          Time.at(seconds)
          other.parse("2026-11-03")
          Struct.new(2026)
        end
      RUBY
    end

    it "ignores a fixed date outside any example or group" do
      expect_no_offenses(<<~RUBY)
        OPENED_ON = Date.new(2026, 11, 3)

        FactoryBot.define do
          factory :invoice do
            due_on { Date.new(2026, 12, 1) }
          end
        end

        module InvoiceHelpers
          def due_on
            Date.new(2026, 12, 1)
          end
        end
      RUBY
    end
  end

  describe "groups that freeze the clock" do
    it "ignores an example or group tagged freeze_time with a time" do
      expect_no_offenses(<<~RUBY)
        context "Invoices", freeze_time: Time.zone.local(2026, 11, 2) do
          context "when overdue" do
            it "shows it" do
              expect(invoice.due_on).to eq(Date.new(2026, 12, 1))
            end
          end
        end
        it "shows it", freeze_time: Time.zone.local(2026, 11, 2) do
          expect(invoice.due_on).to eq(Date.new(2026, 12, 1))
        end
        describe "Invoices", freeze_time: opened_at do
          let(:due_on) { Date.new(2026, 12, 1) }
        end
      RUBY
    end

    it "flags a group tagged with a bare :freeze_time, which gives the hook no time" do
      expect_offense(<<~RUBY)
        describe "Invoices", :freeze_time do
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
        it "shows it", :freeze_time do
          expect(invoice.due_on).to eq(Date.new(2026, 12, 1))
                                       ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a group tagged freeze_time: true, which gives the hook no time" do
      expect_offense(<<~RUBY)
        describe "Invoices", freeze_time: true do
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "reads the freezing tags from FreezingMetadata" do
      cop_config["FreezingMetadata"] = %w[frozen_clock]
      expect_no_offenses(<<~RUBY)
        describe "Invoices", frozen_clock: Time.zone.local(2026, 11, 2) do
          let(:due_on) { Date.new(2026, 12, 1) }
        end
      RUBY
      expect_offense(<<~RUBY)
        describe "Invoices", freeze_time: opened_at do
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "ignores a group with a blockless travel_to in a before hook" do
      expect_no_offenses(<<~RUBY)
        describe "Invoices" do
          before { travel_to(Time.zone.local(2026, 11, 2)) }
          let(:due_on) { Date.new(2026, 12, 1) }
        end
        describe "Invoices" do
          prepend_before do
            setup_school
            travel_to(Time.zone.local(2026, 11, 2))
          end
          let(:due_on) { Date.new(2026, 12, 1) }
        end
      RUBY
    end

    it "ignores a group with an around hook whose travel_to runs the example" do
      expect_no_offenses(<<~RUBY)
        describe "Invoices" do
          around { |example| travel_to(now, &example) }
          let(:due_on) { Date.new(2026, 12, 1) }
        end
        describe "Invoices" do
          around do |example|
            travel_to(Time.zone.local(2026, 11, 2)) { example.run }
          end

          context "when overdue" do
            let(:due_on) { Date.new(2026, 12, 1) }
          end
        end
      RUBY
    end

    it "flags a group whose before hook only calls travel_to with a block, which travels back" do
      expect_offense(<<~RUBY)
        describe "Users" do
          before do
            travel_to(Time.zone.local(2026, 6, 20)) { user.destroy! }
          end

          it "lists the retired user" do
            expect(row.retired_on).to eq(Date.new(2026, 6, 20))
                                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
          end
        end
      RUBY
    end

    it "flags a group whose around hook travels in a block that does not run the example" do
      expect_offense(<<~RUBY)
        describe "Users" do
          around do |example|
            travel_to(Time.zone.local(2026, 6, 20)) { user.destroy! }
            example.run
          end
          let(:retired_on) { Date.new(2026, 6, 20) }
                             ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "flags a bare freeze_time, which pins the moving now, in a hook, an example or a block" do
      expect_offense(<<~RUBY)
        describe "Invoices" do
          before(:each) { freeze_time }
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
        describe "Invoices" do
          around do |example|
            freeze_time { example.run }
          end
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
        it "stamps the hold" do
          freeze_time
          expect(hold.ends_on).to eq(Date.new(2027, 1, 13))
                                     ^^^^^^^^^^^^^^^^^^^^^ #{message}
          freeze_time { expect(Date.new(2027, 1, 13)).to be_future }
                               ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
      RUBY
    end

    it "ignores a group that includes a shared context named in FreezingSharedContexts" do
      cop_config["FreezingSharedContexts"] = ["with a frozen clock"]
      expect_no_offenses(<<~RUBY)
        describe "Invoices" do
          include_context "with a frozen clock"
          let(:due_on) { Date.new(2026, 12, 1) }
        end
      RUBY
    end

    it "ignores an example that calls travel_to without a block in its body" do
      expect_no_offenses(<<~RUBY)
        it "closes the window" do
          session = create(:occurrence, starts_at: Time.utc(2027, 1, 13, 18))
          travel_to(Time.utc(2027, 1, 13, 17, 55))
          expect(session).to be_open
        end
      RUBY
    end

    it "ignores a date inside a travel_to block" do
      expect_no_offenses(<<~RUBY)
        it "closes the window" do
          travel_to(open_day_noon) do
            expect(Date.new(2027, 1, 13)).to be_future
          end
        end
      RUBY
    end

    it "ignores a date built in before_all or let_it_be under a frozen group" do
      expect_no_offenses(<<~RUBY)
        describe "Invoices", freeze_time: Time.zone.local(2026, 11, 2) do
          let_it_be(:invoice) { create(:invoice, due_on: Date.new(2026, 12, 1)) }
          before_all { create(:invoice, due_on: Date.new(2026, 12, 1)) }
        end
      RUBY
    end
  end

  describe "the freeze itself" do
    it "ignores the argument of travel_to and the value of freezing metadata" do
      expect_no_offenses(<<~RUBY)
        describe "Invoices", freeze_time: Time.zone.local(2026, 11, 2) do
        end
        describe "Invoices" do
          it "closes the window" do
            result = travel_to(Time.zone.local(2026, 10, 12, 9)) { publish }
            travel_to(Date.new(2026, 6, 20).in_time_zone + 9.hours) { cancel }
          end
        end
      RUBY
    end

    it "flags a let or a local that a travel_to argument names, since it does not follow a name" do
      expect_offense(<<~RUBY)
        describe "Invoices" do
          let(:closes_at) { Time.utc(2027, 1, 13, 18) }
                            ^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}

          it "closes the window" do
            travel_to(closes_at - 1.second) { expect(window).to be_open }
            now = Time.zone.local(2026, 11, 2, 10)
                  ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
            travel_to(now) { hold }
          end
        end
      RUBY
    end

    it "flags a date passed into a helper that calls travel_to with it" do
      expect_offense(<<~RUBY)
        describe "Invoices" do
          def contested(at:)
            travel_to(at) { contest }
          end

          it "contests it" do
            expect(contested(at: Date.new(2026, 11, 2))).to be_open
                                 ^^^^^^^^^^^^^^^^^^^^^ #{message}
          end
        end
      RUBY
    end
  end

  describe "the real_clock exception" do
    it "ignores the body of an example tagged real_clock with a reason" do
      expect_no_offenses(<<~RUBY)
        it "prints it", real_clock: "formatting only" do
          expect(format_date(Date.new(2026, 11, 3))).to eq("3 Nov 2026")
        end
        it "prints it", real_clock: "formatting only, ticket \#{ticket}" do
          expect(format_date(Date.new(2026, 11, 3))).to eq("3 Nov 2026")
        end
      RUBY
    end

    it "ignores a date in the let, subject, hooks and helpers of a group tagged real_clock with a reason" do
      expect_no_offenses(<<~RUBY)
        describe "Date formatting", real_clock: "formatting only, never compared with now" do
          let(:on) { Date.new(2026, 11, 3) }
          let!(:at) { Time.zone.local(2026, 11, 3, 10) }
          let_it_be(:invoice) { create(:invoice, due_on: Date.new(2026, 12, 1)) }
          subject(:label) { format_date(Date.new(2026, 11, 3)) }
          before { create(:invoice, due_on: Date.new(2026, 12, 1)) }
          before_all { create(:invoice, due_on: Date.new(2026, 12, 1)) }
          prepend_before { create(:invoice, due_on: Date.new(2026, 12, 1)) }
          after { Date.new(2026, 12, 1) }
          around do |example|
            with_date(Date.new(2026, 12, 1)) { example.run }
          end

          def due_on
            Date.new(2026, 12, 1)
          end
        end
      RUBY
    end

    it "flags a literal in an example nested in a group tagged real_clock" do
      expect_offense(<<~RUBY)
        describe "Date formatting", real_clock: "formatting only, never compared with now" do
          let(:on) { Date.new(2026, 11, 3) }

          it "prints it" do
            expect(format_date(Date.new(2026, 11, 3))).to eq("3 Nov 2026")
                               ^^^^^^^^^^^^^^^^^^^^^ #{message}
          end
        end
      RUBY
    end

    it "flags a nested group's own let, hook and helper under a group tagged real_clock" do
      expect_offense(<<~RUBY)
        describe "Invoices", real_clock: "MOV-1 freezes it" do
          context "when overdue" do
            let(:due_on) { Date.new(2026, 12, 1) }
                           ^^^^^^^^^^^^^^^^^^^^^ #{message}
            before { create(:invoice, due_on: Date.new(2026, 12, 1)) }
                                              ^^^^^^^^^^^^^^^^^^^^^ #{message}

            def due_on_date
              Date.new(2026, 12, 1)
              ^^^^^^^^^^^^^^^^^^^^^ #{message}
            end
          end
        end
      RUBY
    end

    it "flags a literal in an it_behaves_like block, which runs as a nested group, under a group tagged real_clock" do
      expect_offense(<<~RUBY)
        describe "Invoices", real_clock: "MOV-1 freezes it" do
          it_behaves_like "an overdue invoice" do
            let(:due_on) { Date.new(2026, 12, 1) }
                           ^^^^^^^^^^^^^^^^^^^^^ #{message}
          end
          it_should_behave_like "an overdue invoice" do
            before { create(:invoice, due_on: Date.new(2026, 12, 1)) }
                                              ^^^^^^^^^^^^^^^^^^^^^ #{message}
          end
        end
      RUBY
    end

    it "ignores a literal in an include_examples or include_context block under a group tagged real_clock" do
      expect_no_offenses(<<~RUBY)
        describe "Invoices", real_clock: "MOV-1 freezes it" do
          include_examples "an overdue invoice" do
            let(:due_on) { Date.new(2026, 12, 1) }
          end
          include_context "with invoices" do
            let(:due_on) { Date.new(2026, 12, 1) }
          end
        end
      RUBY
    end

    it "reads a tag on a nested example or group for its own level, under a tagged group or not" do
      expect_no_offenses(<<~RUBY)
        describe "Invoices", real_clock: "MOV-1 freezes it" do
          let(:on) { Date.new(2026, 11, 3) }

          it "prints it", real_clock: "formatting only" do
            expect(format_date(Date.new(2026, 11, 3))).to eq("3 Nov 2026")
          end

          context "when overdue", real_clock: "formatting only" do
            let(:due_on) { Date.new(2026, 12, 1) }
          end
        end
      RUBY
    end

    it "flags a group's own let when only an example inside it is tagged real_clock" do
      expect_offense(<<~RUBY)
        describe "Invoices" do
          let(:due_on) { Date.new(2026, 12, 1) }
                         ^^^^^^^^^^^^^^^^^^^^^ #{message}

          it "prints it", real_clock: "formatting only" do
            expect(format_date(due_on)).to eq("1 Dec 2026")
          end
        end
      RUBY
    end

    it "reads the tag name from RealClockMetadata" do
      cop_config["RealClockMetadata"] = "wall_clock"
      expect_offense(<<~RUBY)
        it "prints it", wall_clock: "formatting only" do
          expect(format_date(Date.new(2026, 11, 3))).to eq("3 Nov 2026")
        end
        it "lists the sessions" do
          Date.new(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^^ #{message(tag: "wall_clock")}
        end
      RUBY
    end

    it "flags the tag where it carries no reason, and lets nothing through" do
      expect_offense(<<~RUBY)
        it "prints it", :real_clock do
                        ^^^^^^^^^^^ #{tag_message}
          Date.new(2026, 11, 3)
          ^^^^^^^^^^^^^^^^^^^^^ #{message}
        end
        it "prints it", real_clock: true do
                        ^^^^^^^^^^^^^^^^ #{tag_message}
        end
        describe "Formatting", real_clock: "" do
                               ^^^^^^^^^^^^^^ #{tag_message}
        end
        describe "Formatting", real_clock: "  " do
                               ^^^^^^^^^^^^^^^^ #{tag_message}
        end
      RUBY
    end

    it "does not mention rubocop:disable in its messages" do
      expect(tag_message).not_to include("rubocop:disable")
    end
  end
end
