# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Warns about a computed-style or geometry read in a system spec: such a pin belongs in the
      # component or view spec. A read that states an accessibility requirement (a hit target, a
      # focus ring) stays, silenced by an ordinary `rubocop:disable` comment that carries the reason.
      # A method defined in the same file that interpolates a parameter into such a script string
      # (`def measure(script) = page.evaluate_script("#{script}")`) is followed: the strings given to
      # a receiverless call of it are checked like a direct script: a string argument, or a string
      # value of a keyword argument. A string or heredoc with `.squish`, `.strip` or `.chomp` called
      # on it is read through to the string, and the offense is on the whole argument. A bare call of
      # a method defined with `def` in the same file (no receiver, no arguments) is read too: its
      # returned value, the last expression of its body, is the script (the `def` of the nearest
      # enclosing scope first, then any `def` of that name in the file), whether the call is the
      # argument (`page.evaluate_script(measure_script)`) or is interpolated into it
      # (`page.evaluate_script("(#{measure_script})(#{selector.to_json})")`), and the offense is on the
      # whole argument. A bare call of a `let` or `let!` block of the same file is read the same way:
      # the block's value is the script, found by the same lookup. `let_it_be` and `subject` are not
      # read. The cop sees one file at a time, so it does not see a script held in a constant, a
      # `let` or a method of another file and passed by reference
      # (`page.evaluate_script(MemberCardProbe::LINK)`). The only way to have such a read checked is to
      # write the script literal, or a same-file `def` or `let` helper call, at the call site in the spec.
      # @example
      #   # bad
      #   page.evaluate_script("getComputedStyle(el).display")
      #   find("button").native.size
      #
      #   # good, the reason is an accessibility requirement
      #   # rubocop:disable Propitech/StyleReadInSystemSpec -- 44 px hit target
      #   page.evaluate_script("document.querySelector('button').getBoundingClientRect().height")
      #   # rubocop:enable Propitech/StyleReadInSystemSpec
      class StyleReadInSystemSpec < Base
        MSG_SCRIPT = "Do not read a computed style or a box (`%<read>s`) in a system spec: pin it in the " \
                     "component or view spec. A read for an accessibility requirement stays with a " \
                     "`rubocop:disable` comment that gives the reason."
        MSG_NATIVE = "Do not read the element's `%<read>s` in a system spec: pin it in the component or " \
                     "view spec. A read for an accessibility requirement stays with a `rubocop:disable` " \
                     "comment that gives the reason."

        SCRIPT_METHODS = %i[evaluate_script evaluate_async_script execute_script].freeze
        STYLE_READS = %w[getComputedStyle getBoundingClientRect].freeze
        NATIVE_READS = %i[size location].freeze
        SCRIPT_TRIMMERS = %i[squish strip chomp].freeze

        def_node_matcher :native_read?, <<~PATTERN
          (call (call _ :native) {:size :location})
        PATTERN

        # The name of a `let(:name) { ... }` or `let!(:name) { ... }` block; `let_it_be` and
        # `subject` do not match.
        def_node_matcher :let_name, "(block (send nil? {:let :let!} (sym $_)) ...)"

        def on_new_investigation
          super
          @definitions = collect_definitions
          @script_helpers = collect_script_helpers
        end

        def on_send(node)
          if SCRIPT_METHODS.include?(node.method_name)
            check_script(node.arguments)
          elsif script_helper_call?(node)
            check_script(helper_arguments(node))
          elsif NATIVE_READS.include?(node.method_name) && native_read?(node)
            add_offense(node, message: format(MSG_NATIVE, read: "native.#{node.method_name}"))
          end
        end
        alias on_csend on_send

        private

        # Names of the methods this file defines whose body interpolates one of their own
        # parameters into a script string, such as `def measure(script) = page.evaluate_script("#{script}")`.
        def collect_script_helpers
          @definitions.values.flatten.select(&:def_type?).filter_map do |definition|
            definition.method_name if script_helper?(definition)
          end
        end

        # Every `def`, and every `let` or `let!` block, of this file by name, so a call is read
        # wherever the method sits.
        def collect_definitions
          ast = processed_source.ast
          return {} unless ast

          ast.each_node(:def, :block).select { |node| node.def_type? || let_name(node) }
             .group_by { |node| node.def_type? ? node.method_name : let_name(node) }
        end

        def script_helper?(definition)
          parameters = definition.arguments.argument_list.filter_map(&:name)
          definition.each_descendant(:send, :csend).any? do |call|
            SCRIPT_METHODS.include?(call.method_name) && interpolates?(call, parameters)
          end
        end

        def interpolates?(call, parameters)
          call.arguments.any? do |argument|
            argument.dstr_type? && argument.each_node(:lvar).any? do |name|
              parameters.include?(name.children.first)
            end
          end
        end

        def helper_arguments(node)
          node.arguments.flat_map { |argument| argument.hash_type? ? argument.values : [argument] }
        end

        def script_helper_call?(node)
          node.receiver.nil? && @script_helpers.include?(node.method_name)
        end

        # The script itself: the argument, or the receiver of a `.squish`, `.strip` or `.chomp`
        # called on it (`<<~JS.squish`), however many are chained.
        def script_node(argument)
          argument = argument.receiver while argument.send_type? && SCRIPT_TRIMMERS.include?(argument.method_name) &&
                                             argument.receiver
          argument
        end

        def check_script(arguments)
          arguments.each do |argument|
            content = script_content(argument, [])
            read = STYLE_READS.find { |name| content.include?(name) }
            add_offense(argument, message: format(MSG_SCRIPT, read: read)) if read
          end
        end

        # The text of the script an argument holds: a string, the strings of a `dstr`, plus the body
        # of each same-file `def` helper or `let` / `let!` block called bare in the argument or
        # interpolated into it.
        # `seen` holds the helpers already followed, so a helper that calls itself ends the walk.
        def script_content(argument, seen)
          return "" unless argument

          script = script_node(argument)
          if script.str_type? then script.value
          elsif script.dstr_type? then dstr_content(script, seen)
          elsif script.send_type? then helper_content(script, seen)
          else ""
          end
        end

        def dstr_content(script, seen)
          interpolated = script.each_node(:dstr).flat_map(&:children).select(&:begin_type?).flat_map(&:children)
          script.each_node(:str).map(&:value).join + interpolated.map { |child| script_content(child, seen) }.join
        end

        # The text of the script a same-file `def` or `let` block returns, where `call` is a bare call
        # of it: no receiver and no arguments. The value is the body's last expression.
        def helper_content(call, seen)
          definition = helper_definition(call)
          return "" if definition.nil? || seen.include?(definition)

          body = definition.body
          script_content(body&.begin_type? ? body.children.last : body, seen + [definition])
        end

        # The argument-less `def`, or the `let` / `let!` block, of that name whose enclosing scope
        # holds the call; where several do (two example groups defining the same name), the nearest
        # scope's. Where none does (one in a module or `shared_context` of the file that the group
        # includes), the first of that name in the file.
        def helper_definition(call)
          return unless call.receiver.nil? && call.arguments.empty?

          candidates = @definitions.fetch(call.method_name, []).select { |definition| definition.arguments.empty? }
          candidates.select { |definition| in_scope?(call, definition) }
                    .max_by { |definition| definition.each_ancestor.count } || candidates.first
        end

        def in_scope?(call, definition)
          call.each_ancestor.any? { |scope| scope.equal?(definition.parent) }
        end
      end
    end
  end
end
