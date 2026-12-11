# frozen_string_literal: true

module RuboCop
  module Cop
    module Propitech
      # Keeps each event subscriber in its reacting domain, running only that domain's commands.
      # @see https://github.com/propitech/movely/blob/main/docs/events.md Rules 3 and 4 of docs/events.md
      # A subscriber inherits `DomainEvents::AsyncSubscriber` or `DomainEvents::SyncSubscriber` directly, written in
      # full or, inside `module DomainEvents`, by its last name (`AsyncSubscriber`). A class that inherits a
      # subclass of one of them is not checked as a subscriber: the cop sees one file at a time.
      # @example Directory: app/subscribers, BaseClass: [DomainEvents::AsyncSubscriber, DomainEvents::SyncSubscriber]
      #   # bad, in app/subscribers/authorization_disconnect_subscriber.rb
      #   class AuthorizationDisconnectSubscriber < DomainEvents::AsyncSubscriber; end
      #
      #   # bad, in app/subscribers/plans/broadcast_catalogue_subscriber.rb
      #   module Plans
      #     class BroadcastCatalogueSubscriber < DomainEvents::AsyncSubscriber
      #       def handle(event)
      #         Commands::Invoices::Create.call(school: event.data.fetch(:school_id))
      #         DomainEvents::Publisher.new.publish(DomainEvents::Plan::Redrawn, data: {})
      #       end
      #     end
      #   end
      #
      #   # good, in app/subscribers/plans/broadcast_catalogue_subscriber.rb
      #   module Plans
      #     class BroadcastCatalogueSubscriber < DomainEvents::AsyncSubscriber
      #       def handle(event)
      #         Commands::Plans::RedrawCatalogue.call(run_id: event.data.fetch(:run_id))
      #       end
      #     end
      #   end
      class SubscriberShape < Base # rubocop:disable Metrics/ClassLength -- DEBT(MOV-3313): `nest` and `absolute?` are copied from EventName; a shared mixin follow-up clears this
        MSG_PLACE = "Declare subscriber `%<name>s` as `<Domain>::<Reaction>%<suffix>s` in " \
                    "`%<directory>s/<domain>/<reaction>_%<file_suffix>s.rb`: a subscriber belongs to the " \
                    "reacting domain (docs/events.md Rule 3)."
        MSG_BASE = "Make `%<name>s` inherit %<base>s directly: a class named and placed as a subscriber is one " \
                   "(docs/events.md Rule 3)."
        MSG_CHAIN = "Do not publish an event from subscriber `%<name>s`: chain depth is one, so a second hop " \
                    "is a saga planned in its own ticket (docs/events.md Rule 4)."
        MSG_FOREIGN = "Do not call `%<command>s` from subscriber `%<name>s` in `%<domain>s`: let the " \
                      "%<command_domain>s domain subscribe to the event itself, or plan the coordination as " \
                      "a saga (docs/events.md Rules 3 and 4)."

        DEFAULTS = {
          "BaseClass" => %w[DomainEvents::AsyncSubscriber DomainEvents::SyncSubscriber],
          "Directory" => "app/subscribers",
          "NameSuffix" => "Subscriber",
          "CommandsNamespace" => "Commands",
          "EventNamespace" => "DomainEvents",
          "Publisher" => "DomainEvents::Publisher",
          "PublishMethods" => %w[publish]
        }.freeze

        def on_class(node)
          crefs = enclosing_crefs(node)
          path = nest(crefs.last || [], node.identifier)
          if subscriber_base?(node.parent_class, crefs)
            check_place(node, path)
            check_body(node, path)
          elsif in_directory? && path.last.end_with?(option("NameSuffix"))
            report(node.parent_class || node.identifier, MSG_BASE, path, base: base_names)
          end
        end

        private

        def check_place(node, path)
          suffix = option("NameSuffix")
          return if path.size == 2 && path.last.end_with?(suffix) && !base_namespace?(path.first) && placed_at?(path)

          report(node.identifier, MSG_PLACE, path, suffix: suffix, directory: option("Directory"),
                                                   file_suffix: underscore(suffix))
        end

        def check_body(node, path)
          node.body&.each_node(:send, :csend, :const) do |child|
            if child.const_type?
              check_command(child, path)
            elsif publish?(child)
              report(child, MSG_CHAIN, path)
            end
          end
        end

        # A subscriber's domain is its top-level module, and its commands sit under Commands::<Domain>::<Command>;
        # a two-segment name such as the mixin Commands::AdminActor is no domain's command.
        def check_command(const, path)
          return if path.size < 2 || const.parent&.const_type?

          namespace, command_domain, command = const.const_name.split("::")
          return unless namespace == option("CommandsNamespace") && command
          return if command_domain == path.first

          report(const, MSG_FOREIGN, path, command: const.const_name, domain: path.first,
                                           command_domain: command_domain)
        end

        def report(range, message, path, **values)
          add_offense(range, message: format(message, name: path.join("::"), **values))
        end

        def publish?(node)
          return false unless option("PublishMethods").include?(node.method_name.to_s)

          event_class?(node.first_argument) || publisher_receiver?(node.receiver)
        end

        def event_class?(node)
          node&.const_type? && node.const_name.start_with?("#{option("EventNamespace")}::")
        end

        # Matches the publisher and a per-domain subclass of it, such as Bookings::EventPublisher.
        def publisher_receiver?(node)
          publisher = option("Publisher").split("::").last
          node&.each_node(:const)&.any? { |const| const.short_name.to_s.end_with?(publisher) } || false
        end

        def placed_at?(path)
          file = processed_source.path
          return true unless file

          expected = File.join("", option("Directory"), *path.map { |segment| underscore(segment) })
          File.expand_path(file).end_with?("#{expected}.rb")
        end

        def in_directory?
          file = processed_source.path
          file && File.expand_path(file).include?(File.join("", option("Directory"), ""))
        end

        # The superclass names a configured base in full, or by its last segment alone from inside one lexical
        # scope whose full path is that base's namespace (never from a compact `module A::B`, an outer scope, or
        # a leading `::`).
        def subscriber_base?(superclass, crefs)
          superclass&.const_type? && base_classes.any? { |base| base_named?(base, superclass, crefs) }
        end

        def base_named?(base, superclass, crefs)
          name = superclass.const_name
          *namespace, short = base.split("::")
          name == base || (name == short && !absolute?(superclass) && crefs.include?(namespace))
        end

        # A subscriber named for a base's own namespace (`DomainEvents`) sits in no reacting domain.
        def base_namespace?(domain)
          base_classes.any? { |base| base.split("::")[0..-2] == [domain] }
        end

        # `BaseClass` is one name or a list of names; the async and the sync subscriber base both count.
        def base_classes = Array(option("BaseClass"))

        def base_names = base_classes.map { |base| "`#{base}`" }.join(" or ")

        # The full path of each class or module around the node, outermost first.
        def enclosing_crefs(node)
          node.each_ancestor(:class, :module).to_a.reverse.each_with_object([]) do |scope, crefs|
            crefs << nest(crefs.last || [], scope.identifier)
          end
        end

        def nest(outer, const)
          segments = const.const_name.split("::")
          absolute?(const) ? segments : outer + segments
        end

        def absolute?(const)
          const = const.namespace while const.namespace&.const_type?
          const.namespace&.cbase_type? || false
        end

        # Splits a constant name the way ActiveSupport's `underscore` does.
        def underscore(name)
          name.gsub(/([A-Z\d]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
        end

        def option(key)
          cop_config.fetch(key, DEFAULTS.fetch(key))
        end
      end
    end
  end
end
