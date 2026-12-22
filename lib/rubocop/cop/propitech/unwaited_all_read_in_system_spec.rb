# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Flags a Capybara `all` or `find_all` call whose result a system spec reads at once with
      # `map`, `pluck`, `count`, `size` or `length`, when no option makes the call wait for the full
      # list. Capybara's `all` adds `minimum: 1` to a call with no `count:`, `minimum:` or
      # `between:`, so it returns as soon as one element is drawn and the read may see a partial list.
      #
      # `count:` with any value clears the call. A `minimum:` or `between:` value clears it unless the
      # value is one Capybara can meet with one element or none: a literal `minimum:` of 0 or 1, or a
      # literal `between:` range that starts at 0 or 1 or has no start. `maximum:` alone does not
      # clear it. A matcher on an earlier line does not clear it either.
      #
      # The cop reads the call alone. It does not follow a result held in a variable or returned by
      # a helper method, and it does not report other readers (`flat_map`, `last`, `each`). It does
      # not report `all` with no positional or keyword argument (`Member.all.map`), or a call that
      # forwards its options (`all("li", **options)`).
      #
      # @example
      #   # bad
      #   page.all("[role=menuitem]").map(&:text)
      #   all("li", minimum: 1).size
      #
      #   # good
      #   page.all("[role=menuitem]", count: 2).map(&:text)
      #   expect(page).to have_css("li", count: 3)
      class UnwaitedAllReadInSystemSpec < Base
        MSG_LIST = "`%<reader>s` can read a partial list from `%<query>s`. Put the full expected " \
                   "number in the `%<query>s` call itself, as `count:`, even after an earlier matcher."
        MSG_NUMBER = "`%<reader>s` can count a partial list from `%<query>s`. " \
                     "Use `have_css(selector, count: n)` instead of the read."

        LIST_READERS = %i[map pluck].freeze
        RESTRICT_ON_SEND = (LIST_READERS + %i[count size length]).freeze
        QUERIES = %i[all find_all].freeze
        BLOCK_TYPES = %i[block numblock itblock].freeze
        # A `minimum:` or a `between:` start that Capybara's own `minimum: 1` already covers.
        WEAK_BOUNDS = [0, 1].freeze

        def on_send(node)
          query = query_read_by(node)
          return unless query && reported?(query)

          template = LIST_READERS.include?(node.method_name) ? MSG_LIST : MSG_NUMBER
          add_offense(query, message: format(template, reader: node.method_name, query: query.method_name))
        end
        alias on_csend on_send

        private

        def query_read_by(reader)
          receiver = reader.receiver
          return unless receiver

          receiver = receiver.send_node if BLOCK_TYPES.include?(receiver.type)
          receiver if receiver.call_type? && QUERIES.include?(receiver.method_name)
        end

        def reported?(query)
          arguments = query.arguments.reject(&:block_pass_type?)
          return false if arguments.empty? || arguments.any?(&:forwarded_args_type?)

          keywords(arguments.last).all? { |option| option.pair_type? && !waits?(option) }
        end

        def keywords(argument)
          argument.hash_type? && !argument.braces? ? argument.children : []
        end

        def waits?(pair)
          return false unless pair.key.sym_type?

          case pair.key.value
          when :count then true
          when :minimum then !weak_bound?(pair.value)
          when :between then !weak_range?(pair.value)
          else false
          end
        end

        def weak_range?(node)
          node = node.children.first while node.begin_type? && node.children.one?
          node.range_type? && (node.children.first.nil? || weak_bound?(node.children.first))
        end

        def weak_bound?(node)
          node.int_type? && WEAK_BOUNDS.include?(node.value)
        end
      end
    end
  end
end
