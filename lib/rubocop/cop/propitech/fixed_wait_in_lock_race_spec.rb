# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Flags a fixed wait on a thread or a queue in a lock-race spec: `join` with a number, and
      # `pop` with a number for `timeout:`. A loaded machine can outlast the number, so the spec
      # fails or passes by the speed of the machine.
      #
      # A wait is reported inside the block of a `describe` or `context`, bare or on `RSpec`, that is
      # tagged `:lock_race` or `lock_race: true`, at any depth: nested groups, examples, hooks and
      # `def` helpers included. A wait outside every such block is not reported, so a top-level
      # helper, an untagged sibling group and an example that alone carries the tag pass.
      #
      # A number is an integer or float literal written as the argument itself. A fixed wait written
      # another way passes: `5.seconds`, `5 * 60`, or a constant or variable that holds a number.
      # `Queue#shift` and `Queue#deq` are not read.
      #
      # @example
      #   # bad
      #   RSpec.describe Commands::Payments::Undo, :lock_race do
      #     it "waits for the delivery" do
      #       held.pop(timeout: 10)
      #       run.join(5)
      #     end
      #   end
      #
      #   # good
      #   RSpec.describe Commands::Payments::Undo, :lock_race do
      #     it "waits for the delivery" do
      #       expired = after_the_watched_limit
      #       until held.pop(timeout: LockRaces::POLL_SECONDS)
      #         raise "the delivery never took the lock" if expired.call
      #       end
      #       join_unless_blocked(run) # a run that must not block
      #       run.join # to wait for a run to end
      #     end
      #
      #     it "makes the undo wait behind the delivery" do
      #       wait_for_a_backend_to_block # a run that must block
      #     end
      #   end
      class FixedWaitInLockRaceSpec < Base
        # The names are movely's (spec/support/lock_races.rb): a rename there needs the same one in both messages.
        MSG_JOIN = "A loaded machine can outlast a fixed `join`. Use the `LockRaces` helper " \
                   "`join_unless_blocked` for a run that must not block, `wait_for_a_backend_to_block` " \
                   "for one that must, and `join` or `value` with no number to wait for a run to end."
        MSG_POP = "A loaded machine can outlast a fixed `pop(timeout:)`. Poll with " \
                  "`pop(timeout: LockRaces::POLL_SECONDS)` until the proc from " \
                  "`after_the_watched_limit` returns true."

        RESTRICT_ON_SEND = %i[join pop].freeze
        BLOCK_TYPES = %i[block numblock itblock].freeze

        def_node_matcher :fixed_join?, "(call _ :join {int float})"
        def_node_matcher :fixed_pop?, "(call _ :pop ... (hash <(pair (sym :timeout) {int float}) ...>))"
        def_node_matcher :group_metadata, <<~PATTERN
          (send {nil? (const {nil? cbase} :RSpec)} {:describe :context} _ $...)
        PATTERN
        def_node_matcher :lock_race_tag?, "{(sym :lock_race) (hash <(pair (sym :lock_race) true) ...>)}"

        def on_send(node)
          message = message_for(node)
          add_offense(node, message: message) if message && in_lock_race_group?(node)
        end
        alias on_csend on_send

        private

        def message_for(node)
          if fixed_join?(node)
            MSG_JOIN
          elsif fixed_pop?(node)
            MSG_POP
          end
        end

        def in_lock_race_group?(node)
          node.each_ancestor(*BLOCK_TYPES).any? do |block|
            group_metadata(block.send_node)&.any? { |argument| lock_race_tag?(argument) }
          end
        end
      end
    end
  end
end
