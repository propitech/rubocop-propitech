# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Works out the full path of a class or module from the scopes around it, for `EventName` and
      # `SubscriberShape`. It needs nothing from the including cop.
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
      end
    end
  end
end
