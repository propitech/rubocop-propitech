# frozen_string_literal: true

require "spec_helper"
require "rubocop/propitech/plugin"

RSpec.describe RuboCop::Cop::Propitech::CommentBudget, :config do
  def budget_message(max, key)
    "Comments are a YARDoc usage block, a directive, or an external constraint note within the line budget, " \
      "which is #{max} here (`#{key}`); rationale goes to the pull request, Linear or Notion " \
      "(AGENTS.md#code-style)."
  end

  def class_message
    budget_message(1, "MaxClassProseLines")
  end

  def prose_message
    budget_message(2, "MaxProseLines")
  end

  it "passes a directive run spanning a shebang and a frozen_string_literal line" do
    expect_no_offenses(<<~RUBY)
      #!/usr/bin/env ruby
      # frozen_string_literal: true
    RUBY
  end

  it "passes an annotaterb schema block placed directly under a magic comment" do
    expect_no_offenses(<<~RUBY)
      # frozen_string_literal: true
      # == Schema Information
      #
      #  id     :bigint           not null, primary key
      #  amount :integer          not null
      def foo; end
    RUBY
  end

  it "passes a full annotaterb schema block naming every section above a class definition" do
    expect_no_offenses(<<~RUBY)
      # == Schema Information
      # Schema version: 2026_09_01_000000
      #
      # Table name: terms
      #
      # Database name: primary
      #
      #  id        :bigint           not null, primary key
      #  starts_on :date             not null
      #
      # Indexes
      #
      #  index_terms_on_starts_on  (starts_on)
      #
      # Foreign Keys
      #
      #  fk_rails_...  (school_id => schools.id)
      #
      # Check Constraints
      #
      #  terms_ends_after_starts  (ends_on > starts_on)
      #
      # Unique Constraints
      #
      #  terms_uuid_unique  (uuid)
      #
      # Exclusion Constraints
      #
      #  terms_no_overlap_per_school  (school_id WITH =, daterange(starts_on, ends_on) WITH &&)
      #
      # Enums
      #
      #  status  ("draft" or "published")
      #
      class Term; end
    RUBY
  end

  it "passes two lines each carrying a rubocop or a brakeman marker" do
    expect_no_offenses(<<~RUBY)
      # rubocop:disable Metrics/AbcSize
      # brakeman:ignore SQL Injection covering the sanitized upstream input
      def foo; end
    RUBY
  end

  it "passes a YARDoc block with a summary line and two tag lines" do
    expect_no_offenses(<<~RUBY)
      # Retries a webhook.
      # @param payload [Hash]
      # @return [Boolean]
      def retry_webhook(payload); end
    RUBY
  end

  it "passes a YARDoc block of tag lines alone, with no summary line" do
    expect_no_offenses(<<~RUBY)
      # @param payload [Hash]
      # @return [Boolean]
      def retry_webhook(payload); end
    RUBY
  end

  it "passes a YARDoc @example tag with a multi-line indented body" do
    expect_no_offenses(<<~RUBY)
      # Retries a webhook.
      # @example
      #   retry_webhook(payload)
      #   retry_webhook(payload, force: true)
      def retry_webhook(payload); end
    RUBY
  end

  it "passes a bare # separator line placed between two tag lines" do
    expect_no_offenses(<<~RUBY)
      # @param payload [Hash]
      #
      # @return [Boolean]
      def retry_webhook(payload); end
    RUBY
  end

  it "passes a YARDoc block using the @abstract tag" do
    expect_no_offenses(<<~RUBY)
      # @abstract
      class ApplicationCommand; end
    RUBY
  end

  it "passes a summary line followed by an @attr_reader tag above a class definition" do
    expect_no_offenses(<<~RUBY)
      # Wraps a payment provider's refund object.
      # @attr_reader [String] status
      class Refund; end
    RUBY
  end

  it "passes an indented continuation line under an @param tag" do
    expect_no_offenses(<<~RUBY)
      # @param payload [Hash]
      #   a payload carrying the vendor's webhook signature and retry count
      def retry_webhook(payload); end
    RUBY
  end

  it "passes a single prose line naming an external constraint" do
    expect_no_offenses(<<~RUBY)
      # The vendor's webhook caps a retry at three attempts.
      def retry_webhook; end
    RUBY
  end

  it "passes a two-line prose run directly above a method definition" do
    expect_no_offenses(<<~RUBY)
      # The vendor's webhook caps a retry at three attempts before it fails.
      # A fourth attempt is rejected by the gateway itself, ahead of our code.
      def retry_webhook; end
    RUBY
  end

  it "reports a two-line prose run directly above a class definition" do
    line1 = "# The vendor's webhook caps a retry at three attempts before it fails."
    line2 = "# A fourth attempt is rejected by the gateway itself, ahead of our code."
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{class_message}
      #{line2}
      class RetryPolicy; end
    RUBY
  end

  it "reports a three-line prose run directly above a method definition" do
    line1 = "# The vendor's webhook caps a retry at three attempts before it fails."
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{prose_message}
      # A fourth attempt is rejected by the gateway itself, ahead of our code.
      # The circuit breaker then opens for the remainder of the deploy window.
      def retry_webhook; end
    RUBY
  end

  it "passes a two-line summary followed by tag lines above a method definition" do
    expect_no_offenses(<<~RUBY)
      # The vendor's webhook caps a retry at three attempts before it fails.
      # A fourth attempt is rejected by the gateway itself, ahead of our code.
      # @param payload [Hash]
      # @return [Boolean]
      def retry_webhook(payload); end
    RUBY
  end

  it "reports a two-line summary followed by a tag line above a class definition" do
    line1 = "# The vendor's webhook caps a retry at three attempts before it fails."
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{class_message}
      # A fourth attempt is rejected by the gateway itself, ahead of our code.
      # @param payload [Hash]
      class RetryPolicy
        def initialize(payload); end
      end
    RUBY
  end

  context "with MaxClassProseLines configured to 2" do
    let(:cop_config) { { "MaxClassProseLines" => 2 } }

    it "passes a two-line prose run directly above a class definition" do
      expect_no_offenses(<<~RUBY)
        # The vendor's webhook caps a retry at three attempts before it fails.
        # A fourth attempt is rejected by the gateway itself, ahead of our code.
        class RetryPolicy; end
      RUBY
    end
  end

  context "with MaxProseLines configured to 3" do
    let(:cop_config) { { "MaxProseLines" => 3 } }

    it "passes a three-line prose run directly above a method definition" do
      expect_no_offenses(<<~RUBY)
        # The vendor's webhook caps a retry at three attempts before it fails.
        # A fourth attempt is rejected by the gateway itself, ahead of our code.
        # The circuit breaker then opens for the remainder of the deploy window.
        def retry_webhook; end
      RUBY
    end
  end

  it "pins that a =begin and =end block comment never forms a comment run" do
    expect_no_offenses(<<~RUBY)
      =begin
      This spans several lines of block comment prose that would exceed
      any ordinary prose budget if it were treated as a comment run.
      =end
      def foo; end
    RUBY
  end

  it "does not merge a trailing comment on a code line into a one-line summary above a class definition" do
    expect_no_offenses(<<~RUBY)
      x = 1 # a rationale trailing on the code line, long enough to matter
      # Summary.
      class Foo; end
    RUBY
  end

  it "reports a run mixing a frozen_string_literal directive with prose lines" do
    line = "# frozen_string_literal: true"
    expect_offense(<<~RUBY)
      #{line}
      #{"^" * line.length} #{prose_message}
      # This also explains why the retry path re-verifies the payload here.
      # It stays this way because the vendor's webhook signs each retry once.
    RUBY
  end

  it "passes three lines each carrying a reek marker" do
    expect_no_offenses(<<~RUBY)
      # :reek:TooManyMethods
      # :reek:FeatureEnvy { enabled: false }
      # :reek:UtilityFunction
      def foo; end
    RUBY
  end

  it "reports a three-line prose run where each line mentions a rubocop, reek or brakeman marker mid-sentence" do
    line1 = "# We keep this because rubocop: flags the alternative pattern here"
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{prose_message}
      # We also note that reek: complains about the very same shape too
      # And brakeman: raises a similar warning against this construct
      def foo; end
    RUBY
  end

  it "reports a two-line prose run directly above a module definition" do
    line1 = "# The vendor's webhook caps a retry at three attempts before it fails."
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{class_message}
      # A fourth attempt is rejected by the gateway itself, ahead of our code.
      module Refunds; end
    RUBY
  end

  it "reports a two-line prose run directly above a `class << self` reopening" do
    line1 = "# The vendor's webhook caps a retry at three attempts before it fails."
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{class_message}
      # A fourth attempt is rejected by the gateway itself, ahead of our code.
      class << self
      end
    RUBY
  end

  it "reports a prose line followed by a schema information block" do
    line1 = "# Tracks who requested each refund and why."
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{class_message}
      # == Schema Information
      #
      #  id     :bigint           not null, primary key
      #  amount :integer          not null
      class Refund; end
    RUBY
  end

  it "reports a prose line placed directly under a schema information block above a class definition" do
    line1 = "# == Schema Information"
    expect_offense(<<~RUBY)
      #{line1}
      #{"^" * line1.length} #{class_message}
      #
      #  id :bigint           not null, primary key
      # This column keeps a paranoia timestamp for the soft-delete gem.
      class Refund; end
    RUBY
  end

  describe "MaxCommentLineLength" do
    def line_message(length, max = 100)
      format(described_class::LINE_MSG, length: length, max: max)
    end

    def excess(line, max = 100)
      "#{" " * max}#{"^" * (line.length - max)}"
    end

    it "passes an indented comment line of exactly 100 characters from its #" do
      line = "# #{"a" * 48} #{"b" * 49}"
      expect_no_offenses(<<~RUBY)
        def foo
          #{line}
          bar
        end
      RUBY
    end

    it "reports a comment line of 101 characters at its own position" do
      line = "# #{"a" * 48} #{"b" * 50}"
      expect_offense(<<~RUBY)
        def foo
          #{line}
          #{excess(line)} #{line_message(101)}
          bar
        end
      RUBY
    end

    it "reports each over-long line of a run, separately from the run budget" do
      line = "# #{"a" * 48} #{"b" * 50}"
      expect_offense(<<~RUBY)
        #{line}
        #{"^" * line.length} #{prose_message}
        #{excess(line)} #{line_message(101)}
        # A second prose line.
        #{line}
        #{excess(line)} #{line_message(101)}
        def foo; end
      RUBY
    end

    it "passes over-long directive lines: a magic comment, markers and a schema block" do
      detail = "#  terms_no_overlap  (school_id WITH =, daterange(starts_on, ends_on) WITH &&) #{"x" * 40}"
      expect_no_offenses(<<~RUBY)
        # frozen_string_literal: true
        # == Schema Information
        #
        #{detail}
        class Term
          # rubocop:disable Metrics/AbcSize, Metrics/MethodLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
          # :reek:FeatureEnvy { enabled: false, exclude: [refund_amount_for_the_partial_reversal_of_a_settled_charge] }
          # brakeman:ignore SQL Injection covering the sanitized upstream input from the vendor's signed webhook payload
          def foo; end
        end
      RUBY
    end

    it "passes an over-long line whose text is a single token, such as a URL" do
      url = "https://docs.stripe.com/api/refunds/object##{"refund_object-destination_details" * 3}"
      expect_no_offenses(<<~RUBY)
        # @see
        #   #{url}
        def foo; end
      RUBY
    end

    it "reports an over-long indented continuation under a YARD tag" do
      line = "#   a payload carrying the vendor's webhook signature, its retry count and #{"z" * 30}"
      expect_offense(<<~RUBY)
        # @param payload [Hash]
        #{line}
        #{excess(line)} #{line_message(line.length)}
        def retry_webhook(payload); end
      RUBY
    end

    it "ignores a trailing comment on a code line" do
      expect_no_offenses(<<~RUBY)
        x = 1 # #{"a trailing note " * 8}
      RUBY
    end

    context "with MaxCommentLineLength configured to 40" do
      let(:cop_config) { { "MaxCommentLineLength" => 40 } }

      it "reports a 41-character line and passes a 40-character one" do
        long = "# #{"a" * 19} #{"b" * 19}"
        short = "# #{"a" * 18} #{"b" * 19}"
        expect_offense(<<~RUBY)
          #{short}
          def foo; end

          #{long}
          #{excess(long, 40)} #{line_message(41, 40)}
          def bar; end
        RUBY
      end
    end
  end
end
