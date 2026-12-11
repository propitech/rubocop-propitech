# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Works out the full path of a class or module from the scopes around it, and splits a constant name into
      # words, for `EventName` and `SubscriberShape`. It needs nothing from the including cop.
      module ConstantPaths
        private

        # The full path of each class or module around the node, outermost first.
        def enclosing_crefs(node)
          node.each_ancestor(:class, :module).to_a.reverse.each_with_object([]) do |scope, crefs|
            crefs << nest(crefs.last || [], scope.identifier)
          end
        end

        # The path a constant name has when written inside the scope `outer`; a leading `::` ignores the scope.
        def nest(outer, const)
          segments = const.const_name.split("::")
          const.absolute? ? segments : outer + segments
        end

        # Splits a constant name into lowercase words joined by `_`, the way ActiveSupport's `underscore` does.
        def underscore(name)
          name.gsub(/([A-Z\d]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
        end
      end
    end
  end
end
