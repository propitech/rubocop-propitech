# frozen_string_literal: true

require_relative "fixed_date_clock_freeze"

module RuboCop
  module Cop
    module Propitech
      # Flags a fixed date or time built from literals (`Date.new(2026, 11, 3)`, `Time.zone.local(...)`,
      # `Time.zone.parse("2026-11-03")`) inside an example or group that does not freeze the clock: the
      # example passes until that date passes, then fails on every pull request.
      #
      # The clock is frozen when the example, or a group around it in the same file, is tagged with
      # `FreezingMetadata` given a time, has a `before` hook that calls `travel_to` without a block (or
      # an `around` hook whose `travel_to` runs the example), includes a context named in
      # `FreezingSharedContexts`, or calls `travel_to` without a block in its own body. A `travel_to`
      # block freezes only its body. A bare `freeze_time` call never freezes: it pins the moving now. A
      # bare `:freeze_time` tag and `freeze_time: true` never freeze either: they give no time. The
      # cop reads the group's freeze, not the hook the date sits in, so `before_all` and `let_it_be` under
      # a frozen group are left alone. An argument of `travel_to` and a value of freezing metadata are the
      # freeze and never reported.
      #
      # A time never compared with now goes under `RealClockMetadata` with a non-empty reason
      # (`real_clock: "never compared with now"`); the tag without a reason is reported. The tag covers
      # its own level only: on an example, that example's body; on a group, the group's own `let`,
      # `subject`, hooks and `def` helpers. A nested example or group needs its own tag or a freeze, and
      # an `it_behaves_like` block is a nested group; an `include_examples` block is the group's own.
      # @example
      #   # bad
      #   it "lists the November sessions" do
      #     create(:occurrence, starts_at: Time.zone.local(2026, 11, 3, 10))
      #   end
      #
      #   # good
      #   it "lists the November sessions", freeze_time: Time.zone.local(2026, 11, 2) do
      #     create(:occurrence, starts_at: Time.zone.local(2026, 11, 3, 10))
      #   end
      class FixedDateWithoutFrozenClock < Base
        include FixedDateClockFreeze

        MSG = "Do not build a fixed date in an example that runs on the real clock: it passes until that " \
              "date passes, then fails on every pull request. Give the clock a fixed time: tag the group " \
              "`freeze_time: Time.zone.local(...)`, or call `travel_to(Time.zone.local(...))` without a " \
              "block in a `before` hook. A `freeze_time` with no time (a bare call, a bare `:freeze_time` " \
              "tag or `freeze_time: true`) does not help. If the date is never compared with now, tag the " \
              "example or group it sits in `%<tag>s: \"<reason>\"` instead."
        TAG_MSG = "Give `%<tag>s` a reason as a non-empty string, such as " \
                  "`%<tag>s: \"never compared with now\"`; without one it does not let a fixed date through."

        DEFAULTS = {
          "FreezingMetadata" => %w[freeze_time],
          "FreezingSharedContexts" => [],
          "RealClockMetadata" => "real_clock"
        }.freeze

        NUMERIC_CONSTRUCTORS = %i[new civil local utc gm mktime].freeze
        EPOCH_CONSTRUCTORS = %i[at].freeze
        STRING_CONSTRUCTORS = %i[parse iso8601 strptime].freeze
        STRING_CONVERSIONS = %i[to_date to_time to_datetime in_time_zone].freeze
        YEAR = /(?<!\d)\d{4}(?!\d)/

        EXAMPLE_METHODS = %i[
          describe context feature shared_examples shared_examples_for shared_context example_group
          it specify scenario example its focus pending skip
          fdescribe fcontext ffeature fit fspecify fscenario fexample
          xdescribe xcontext xfeature xit xspecify xscenario xexample
        ].freeze

        NESTING_INCLUDES = %i[it_behaves_like it_should_behave_like].freeze

        RESTRICT_ON_SEND = (
          NUMERIC_CONSTRUCTORS + EPOCH_CONSTRUCTORS + STRING_CONSTRUCTORS + STRING_CONVERSIONS + EXAMPLE_METHODS
        ).uniq.freeze

        def_node_matcher :date_receiver?, <<~PATTERN
          {
            (const {nil? cbase} {:Time :Date :DateTime})
            (send (const {nil? cbase} :Time) :zone)
          }
        PATTERN

        def on_send(node)
          check_real_clock_tag(node) if EXAMPLE_METHODS.include?(node.method_name)
          return unless fixed_date?(node) && example_context?(node)
          return if freeze_value?(node) || real_clock_context?(node)
          return if clock_frozen?(node)

          add_offense(node, message: format(MSG, tag: real_clock_tag))
        end

        private

        def fixed_date?(node)
          return dated_string?(node.receiver) if STRING_CONVERSIONS.include?(node.method_name)

          date_receiver?(node.receiver) && literal_first_argument?(node, node.method_name)
        end

        def literal_first_argument?(node, name)
          first = node.first_argument
          return false unless first

          if NUMERIC_CONSTRUCTORS.include?(name)
            !zone_receiver?(node, name) && first.int_type?
          elsif EPOCH_CONSTRUCTORS.include?(name)
            first.int_type? || first.float_type?
          else
            STRING_CONSTRUCTORS.include?(name) && dated_string?(first)
          end
        end

        # `Time.zone` builds only with `local`; `Time.zone.new` is not a constructor.
        def zone_receiver?(node, name)
          node.receiver.send_type? && name != :local
        end

        def dated_string?(node)
          node&.str_type? && YEAR.match?(node.value)
        end

        # The tag covers its own level only: the nearest example or group around the node must carry it.
        # A literal in a nested example or a nested group's own `let`, hook or helper needs its own tag.
        # An `it_behaves_like` block runs as a nested group, so it is a level of its own that carries no
        # tag; an `include_examples` or `include_context` block runs in the current group.
        def real_clock_context?(node)
          owner = node.each_ancestor(:block, :numblock, :itblock).find do |block|
            example_call?(block.send_node) || nesting_include?(block.send_node)
          end
          return false if owner.nil? || nesting_include?(owner.send_node)

          real_clock_pairs(owner.send_node).any? { |pair| reason?(pair.value) }
        end

        def nesting_include?(call)
          call.receiver.nil? && NESTING_INCLUDES.include?(call.method_name)
        end

        # A bare tag, or a tag whose value is not a non-empty string, carries no reason.
        def check_real_clock_tag(call)
          bare_tags = call.arguments.select { |argument| real_clock_key?(argument) }
          unreasoned = real_clock_pairs(call).reject { |pair| reason?(pair.value) }
          (bare_tags + unreasoned).each { |tag| add_offense(tag, message: format(TAG_MSG, tag: real_clock_tag)) }
        end

        def real_clock_pairs(call)
          call.arguments.select(&:hash_type?).flat_map(&:pairs).select { |pair| real_clock_key?(pair.key) }
        end

        def real_clock_key?(node)
          node.sym_type? && node.value.to_s == real_clock_tag
        end

        def reason?(value)
          (value.str_type? && !value.value.strip.empty?) || value.dstr_type?
        end

        def freezing_metadata
          Array(cop_config.fetch("FreezingMetadata", DEFAULTS.fetch("FreezingMetadata"))).map { |name| bare(name) }
        end

        def freezing_shared_contexts
          Array(cop_config.fetch("FreezingSharedContexts", DEFAULTS.fetch("FreezingSharedContexts"))).map(&:to_s)
        end

        def real_clock_tag
          bare(cop_config.fetch("RealClockMetadata", DEFAULTS.fetch("RealClockMetadata")))
        end

        def bare(name)
          name.to_s.delete_prefix(":")
        end
      end
    end
  end
end
