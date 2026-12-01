# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Reads whether the clock is frozen around a node for `FixedDateWithoutFrozenClock`. The host cop
      # supplies `EXAMPLE_METHODS`, `freezing_metadata` and `freezing_shared_contexts`.
      module FixedDateClockFreeze
        HOOK_METHODS = %i[before prepend_before append_before around].freeze
        BLOCK_TYPES = %i[block numblock itblock].freeze

        private

        # True where an enclosing block freezes the clock for the node: a `travel_to` block, or an example
        # or group that is tagged with freezing metadata given a time, has a freezing hook or shared context,
        # or calls `travel_to` without a block in its own body. A bare `freeze_time` call pins the moving
        # now, and a bare tag gives no time, so neither counts.
        def clock_frozen?(node)
          node.each_ancestor(*BLOCK_TYPES).any? do |block|
            call = block.send_node
            next true if travel_to?(call)
            next false unless example_call?(call)

            freezing_tagged?(call) || statements_of(block).any? { |statement| freezing_statement?(statement) }
          end
        end

        def freezing_statement?(statement)
          freezing_hook?(statement) || freezing_shared_context?(statement) || blockless_travel_to?(statement)
        end

        # A `travel_to` block in a `before` hook travels back when its block ends, so only a blockless one
        # freezes the group; an `around` hook also freezes it with a block that runs the example.
        def freezing_hook?(statement)
          return false unless BLOCK_TYPES.include?(statement.type)

          call = statement.send_node
          return false unless call.receiver.nil? && HOOK_METHODS.include?(call.method_name)

          statement.each_node(:send).any? do |send|
            blockless_travel_to?(send) || (call.method?(:around) && travel_to_around_run?(send))
          end
        end

        def blockless_travel_to?(node)
          travel_to?(node) && !node.block_literal? && !node.block_argument?
        end

        # `travel_to(time, &example)`, or a `travel_to` block that calls `run` or `call` on the example.
        def travel_to_around_run?(send)
          return false unless travel_to?(send)
          return true if send.block_argument?

          send.block_literal? &&
            send.block_node.each_node(:send).any? { |inner| inner.method?(:run) || inner.method?(:call) }
        end

        def travel_to?(node)
          node.send_type? && node.receiver.nil? && node.method?(:travel_to)
        end

        def freezing_shared_context?(statement)
          return false unless statement.send_type? && statement.receiver.nil? && statement.method?(:include_context)

          name = statement.first_argument
          (name&.str_type? || name&.sym_type?) && freezing_shared_contexts.include?(name.value.to_s)
        end

        # Only a tag with a time freezes: `freeze_time: Time.zone.local(...)`, a variable, or any value but
        # a literal `true`, `false` or `nil`. A bare `:freeze_time` symbol is `true` in RSpec metadata, so
        # it and `freeze_time: true` give the hook no time to travel to.
        def freezing_tagged?(call)
          call.arguments.select(&:hash_type?).flat_map(&:pairs).any? do |pair|
            freezing_key?(pair.key) && !pair.value.falsey_literal? && !pair.value.true_type?
          end
        end

        def freezing_key?(node)
          node.sym_type? && freezing_metadata.include?(node.value.to_s)
        end

        # The freeze itself: an argument of `travel_to`, or the value of freezing metadata.
        def freeze_value?(node)
          node.each_ancestor(:send, :pair).any? do |ancestor|
            if ancestor.send_type?
              ancestor.receiver.nil? && ancestor.method?(:travel_to)
            else
              freezing_key?(ancestor.key)
            end
          end
        end

        def example_call?(call)
          self.class::EXAMPLE_METHODS.include?(call.method_name)
        end

        def example_context?(node)
          node.each_ancestor(:block, :numblock, :itblock).any? { |block| example_call?(block.send_node) }
        end

        def statements_of(block)
          body = block.body
          body&.begin_type? ? body.children : [body].compact
        end
      end
    end
  end
end
