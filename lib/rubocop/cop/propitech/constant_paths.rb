# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Works out the full path of a class or module from the scopes around it, decides whether a superclass
      # names a configured base, and splits a constant name into words, for `EventName` and `SubscriberShape`.
      # It needs nothing from the including cop.
      module ConstantPaths
        private

        # The full path of each class or module around the node, outermost first; nil when any of them is written
        # under a root the cop cannot read (see `nest`), so an unknown scope never reads as the top level.
        def enclosing_crefs(node)
          crefs = []
          node.each_ancestor(:class, :module).to_a.reverse_each do |scope|
            path = nest(crefs.last || [], scope.identifier)
            return nil unless path

            crefs << path
          end
          crefs
        end

        # The scopes around a class and its own full path, as `[crefs, path]`; nil when either is unknown.
        def class_path(node)
          crefs = enclosing_crefs(node)
          path = nest(crefs.last || [], node.identifier) if crefs
          [crefs, path] if path
        end

        # The path a constant name has when written inside the scope `outer`; a leading `::` ignores the scope.
        # A `self` root (`self::Booked`) is the scope `outer`, as in Ruby inside a class or module (at the top
        # level Ruby refuses it; the path is then the top-level one). Any other root that is not a constant
        # (`foo::Booked`, `@x::Booked`) has no known value: the path is nil.
        def nest(outer, const)
          return unless known_root?(const)

          segments = const.const_name.split("::").reject(&:empty?)
          const.absolute? ? segments : outer + segments
        end

        # Whether a constant path starts at a root the cop can read: none, a constant, a leading `::` or `self`.
        # Any other root (`foo::X`, `@x::X`) has a value known only at run time. Call it on a constant node only.
        def known_root?(const)
          root = const.each_path.first
          root.nil? || root.const_type? || root.cbase_type? || root.self_type?
        end

        # Whether the superclass names the base class `namespace + [short]`, written inside the scopes `crefs`:
        # in full, by its last name alone from a scope whose full path is the namespace (never from an outer
        # scope, a compact `module A::B` or a leading `::`), or under a `self` root (`self::Event`). A `self`
        # superclass is the scope the class sits in (`crefs.last`, the top level when empty) plus its name, and
        # counts only where that path is the base's own; at the top level (where Ruby refuses it) it reads as a
        # top-level path. Under any other root that is not a constant (`foo::Event`) it is not the base.
        def base_named?(superclass, crefs, namespace, short)
          if superclass.each_path.first&.self_type?
            nest(crefs.last || [], superclass) == [*namespace, short]
          else
            name = superclass.const_name
            name == [*namespace, short].join("::") ||
              (name == short && !superclass.absolute? && crefs.include?(namespace))
          end
        end

        # Splits a constant name into lowercase words joined by `_`, the way ActiveSupport's `underscore` does.
        def underscore(name)
          name.gsub(/([A-Z\d]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
        end
      end
    end
  end
end
