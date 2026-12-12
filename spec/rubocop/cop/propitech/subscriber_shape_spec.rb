# frozen_string_literal: true

require "spec_helper"
require "rubocop/propitech/plugin"

RSpec.describe RuboCop::Cop::Propitech::SubscriberShape, :config do
  def place_message(name, directory: "app/subscribers")
    format(described_class::MSG_PLACE, name: name, suffix: "Subscriber", directory: directory,
                                       file_suffix: "subscriber")
  end

  def base_message(name, base: "`DomainEvents::AsyncSubscriber` or `DomainEvents::SyncSubscriber`")
    format(described_class::MSG_BASE, name: name, base: base)
  end

  def chain_message(name)
    format(described_class::MSG_CHAIN, name: name)
  end

  def foreign_message(command, name, domain, command_domain)
    format(described_class::MSG_FOREIGN, command: command, name: name, domain: domain,
                                         command_domain: command_domain)
  end

  context "with the place of a subscriber" do
    it "passes a subscriber in its domain module at the generator's path" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/broadcast_catalogue_subscriber.rb")
        module Plans
          class BroadcastCatalogueSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              Commands::Plans::RedrawCatalogue.call(run_id: event.data.fetch(:run_id))
            end
          end
        end
      RUBY
    end

    it "passes a compact name and an absolute base class" do
      expect_no_offenses(<<~RUBY, "app/subscribers/platform_billing/settle_invoice_subscriber.rb")
        class PlatformBilling::SettleInvoiceSubscriber < ::DomainEvents::AsyncSubscriber; end
      RUBY
    end

    it "flags a subscriber in no domain module" do
      expect_offense(<<~RUBY, "app/subscribers/authorization_disconnect_subscriber.rb")
        class AuthorizationDisconnectSubscriber < DomainEvents::AsyncSubscriber
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{place_message("AuthorizationDisconnectSubscriber")}
        end
      RUBY
    end

    it "flags a subscriber nested one module too deep" do
      expect_offense(<<~RUBY, "app/subscribers/plans/catalogue/redraw_subscriber.rb")
        module Plans
          module Catalogue
            class RedrawSubscriber < DomainEvents::AsyncSubscriber; end
                  ^^^^^^^^^^^^^^^^ #{place_message("Plans::Catalogue::RedrawSubscriber")}
          end
        end
      RUBY
    end

    it "flags a subscriber whose name lacks the suffix" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw.rb")
        module Plans
          class Redraw < DomainEvents::AsyncSubscriber; end
                ^^^^^^ #{place_message("Plans::Redraw")}
        end
      RUBY
    end

    it "flags a subscriber outside the subscribers directory" do
      expect_offense(<<~RUBY, "app/business_logic/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^ #{place_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "flags a subscriber whose file does not match its name" do
      expect_offense(<<~RUBY, "app/subscribers/bookings/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^ #{place_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "passes a subscriber whose name holds an acronym at its underscored path" do
      expect_no_offenses(<<~RUBY, "app/subscribers/imports/import_csv_subscriber.rb")
        module Imports
          class ImportCSVSubscriber < DomainEvents::AsyncSubscriber; end
        end
      RUBY
    end

    it "checks only the name when the source has no file" do
      expect_no_offenses(<<~RUBY)
        module Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber; end
        end
      RUBY
    end

    it "passes the subscriber base itself" do
      expect_no_offenses(<<~RUBY, "app/business_logic/domain_events/subscriber.rb")
        module DomainEvents
          class Subscriber < ApplicationJob; end
        end
      RUBY
    end
  end

  context "with the base class of a subscriber" do
    it "passes a synchronous subscriber inheriting DomainEvents::SyncSubscriber" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < DomainEvents::SyncSubscriber
            def handle(event)
              Commands::Plans::Redraw.call(run_id: event.data.fetch(:run_id))
            end
          end
        end
      RUBY
    end

    it "applies the body checks to a synchronous subscriber" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < DomainEvents::SyncSubscriber
            def handle(event)
              Commands::Invoices::Create.call
              ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{foreign_message("Commands::Invoices::Create", "Plans::RedrawSubscriber", "Plans", "Invoices")}
            end
          end
        end
      RUBY
    end

    it "flags the retired DomainEvents::Subscriber base, which the default no longer accepts" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < DomainEvents::Subscriber; end
                                   ^^^^^^^^^^^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "passes an asynchronous subscriber inheriting DomainEvents::AsyncSubscriber" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              Commands::Plans::Redraw.call(run_id: event.data.fetch(:run_id))
            end
          end
        end
      RUBY
    end

    it "does not check a class that inherits a subclass of a base as a subscriber, and keeps its base offense" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < ApplicationSubscriber
                                   ^^^^^^^^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
            def handle(event)
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end

    it "does not check a class that inherits a subclass of a base outside the subscribers directory" do
      expect_no_offenses(<<~RUBY, "app/business_logic/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < ApplicationSubscriber
            def handle(event)
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end

    it "does not check the child of an intermediate base defined in the same file, under the subscribers directory" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class ApplicationSubscriber < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^^^^^^ #{place_message("Plans::ApplicationSubscriber")}
          class RedrawSubscriber < ApplicationSubscriber
                                   ^^^^^^^^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
            def handle(event)
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end

    it "does not check the child of an intermediate base defined in the same file, outside the directory" do
      expect_offense(<<~RUBY, "app/business_logic/plans/redraw_subscriber.rb")
        module Plans
          class ApplicationSubscriber < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^^^^^^ #{place_message("Plans::ApplicationSubscriber")}
          class RedrawSubscriber < ApplicationSubscriber
            def handle(event)
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end

    it "matches a subscribers folder of a pack with no pack glob" do
      expect_no_offenses(<<~RUBY, "packs/billing/app/subscribers/billing/settle_subscriber.rb")
        module Billing
          class SettleSubscriber < DomainEvents::SyncSubscriber; end
        end
      RUBY
    end

    it "flags a subscriber in the old jobs folder" do
      expect_offense(<<~RUBY, "app/jobs/plans/old_subscriber.rb")
        module Plans
          class OldSubscriber < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^^ #{place_message("Plans::OldSubscriber")}
        end
      RUBY
    end

    it "flags a class named and placed as a subscriber with another base class" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < ApplicationJob; end
                                   ^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "flags a class named and placed as a subscriber with no base class" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        class Plans::RedrawSubscriber; end
              ^^^^^^^^^^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
      RUBY
    end

    it "passes a class named as a subscriber outside the subscribers directory" do
      expect_no_offenses(<<~RUBY, "app/models/newsletter_subscriber.rb")
        class NewsletterSubscriber < ApplicationRecord; end
      RUBY
    end

    it "passes a job in the subscribers directory that is not named as a subscriber" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/broadcast_catalogue_job.rb")
        module Plans
          class BroadcastCatalogueJob < ApplicationJob; end
        end
      RUBY
    end
  end

  context "with a base class written relative to the base's namespace" do
    it "checks a bare AsyncSubscriber inside module DomainEvents like the full name" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/plans/redraw_subscriber.rb")
        module DomainEvents
          module Plans
            class RedrawSubscriber < AsyncSubscriber; end
                  ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::Plans::RedrawSubscriber")}
          end
        end
      RUBY
    end

    it "checks a bare SyncSubscriber inside module DomainEvents, its body included" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/plans/redraw_subscriber.rb")
        module DomainEvents
          module Plans
            class RedrawSubscriber < SyncSubscriber
                  ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::Plans::RedrawSubscriber")}
              def handle(event)
                DomainEvents::Publisher.new.publish(DomainEvents::Plan::Redrawn, data: {})
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{chain_message("DomainEvents::Plans::RedrawSubscriber")}
              end
            end
          end
        end
      RUBY
    end

    it "reports a subscriber placed in the base's own namespace, relative base" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::RedrawSubscriber")}
        end
      RUBY
    end

    it "reports a subscriber placed in the base's own namespace, full base" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::RedrawSubscriber")}
        end
      RUBY
    end

    it "applies the foreign-command check to a bare base nested below DomainEvents" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/plans/redraw_subscriber.rb")
        module DomainEvents
          module Plans
            class RedrawSubscriber < AsyncSubscriber
                  ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::Plans::RedrawSubscriber")}
              def handle(event)
                Commands::Invoices::Create.call
                ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{foreign_message("Commands::Invoices::Create", "DomainEvents::Plans::RedrawSubscriber", "DomainEvents", "Invoices")}
              end
            end
          end
        end
      RUBY
    end

    it "does not check a bare base with no enclosing DomainEvents, under the subscribers directory" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < AsyncSubscriber; end
                                   ^^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "does not check a bare base inside an outer module around DomainEvents" do
      expect_offense(<<~RUBY, "app/subscribers/outer/domain_events/redraw_subscriber.rb")
        module Outer
          module DomainEvents
            class RedrawSubscriber < AsyncSubscriber; end
                                     ^^^^^^^^^^^^^^^ #{base_message("Outer::DomainEvents::RedrawSubscriber")}
          end
        end
      RUBY
    end

    it "does not check a bare base inside a compact module DomainEvents::Plans" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/plans/redraw_subscriber.rb")
        module DomainEvents::Plans
          class RedrawSubscriber < AsyncSubscriber; end
                                   ^^^^^^^^^^^^^^^ #{base_message("DomainEvents::Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "does not check a compact class name with a bare base" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        class DomainEvents::RedrawSubscriber < AsyncSubscriber; end
                                               ^^^^^^^^^^^^^^^ #{base_message("DomainEvents::RedrawSubscriber")}
      RUBY
    end

    it "does not check a bare base written with a leading ::" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < ::AsyncSubscriber; end
                                   ^^^^^^^^^^^^^^^^^ #{base_message("DomainEvents::RedrawSubscriber")}
        end
      RUBY
    end

    it "does not check a bare base outside the subscribers directory" do
      expect_no_offenses(<<~RUBY, "app/business_logic/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < AsyncSubscriber
            def handle(event)
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end

    it "does not check Other::AsyncSubscriber under the subscribers directory" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < Other::AsyncSubscriber; end
                                   ^^^^^^^^^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "does not check Other::AsyncSubscriber written inside module DomainEvents" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module DomainEvents
          module Plans
            class RedrawSubscriber < Other::AsyncSubscriber; end
                                     ^^^^^^^^^^^^^^^^^^^^^^ #{base_message("DomainEvents::Plans::RedrawSubscriber")}
          end
        end
      RUBY
    end

    it "does not check Other::AsyncSubscriber outside the subscribers directory" do
      expect_no_offenses(<<~RUBY, "app/business_logic/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < Other::AsyncSubscriber
            def handle(event)
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end

    it "does not check Other::AsyncSubscriber written inside module DomainEvents, outside the directory" do
      expect_no_offenses(<<~RUBY, "app/business_logic/plans/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < Other::AsyncSubscriber
            def handle(event)
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end
  end

  context "with a subscriber that publishes" do
    it "flags a publish through the publisher" do
      expect_offense(<<~RUBY)
        module Notifications
          class BookingConfirmationSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              DomainEvents::Publisher.new.publish(DomainEvents::Notification::Sent, data: {})
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{chain_message("Notifications::BookingConfirmationSubscriber")}
            end
          end
        end
      RUBY
    end

    it "flags a publish through a domain's own publisher" do
      expect_offense(<<~RUBY)
        module Notifications
          class BookingConfirmationSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              Notifications::EventPublisher.new(actor: nil).publish(event_class, data: {})
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{chain_message("Notifications::BookingConfirmationSubscriber")}
            end
          end
        end
      RUBY
    end

    it "flags a publish of an event class through a held publisher" do
      expect_offense(<<~RUBY)
        module Notifications
          class BookingConfirmationSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              publisher&.publish(DomainEvents::Notification::Sent, data: {})
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{chain_message("Notifications::BookingConfirmationSubscriber")}
            end
          end
        end
      RUBY
    end

    it "passes a publish outside a subscriber" do
      expect_no_offenses(<<~RUBY)
        module Commands
          module Bookings
            class Book < ApplicationCommand
              def execute
                Bookings::EventPublisher.new(actor: user).publish(DomainEvents::Booking::Booked, data: {})
              end
            end
          end
        end
      RUBY
    end

    it "passes a publish-named call that is no event" do
      expect_no_offenses(<<~RUBY)
        module Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              channel.publish(:redraw, event.data)
            end
          end
        end
      RUBY
    end
  end

  context "with the commands a subscriber calls" do
    it "flags a command of another domain" do
      expect_offense(<<~RUBY)
        module Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              Commands::Invoices::Create.call(school_id: event.data.fetch(:school_id))
              ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{foreign_message("Commands::Invoices::Create", "Plans::RedrawSubscriber", "Plans", "Invoices")}
            end
          end
        end
      RUBY
    end

    it "flags an absolute reference to a command of another domain" do
      expect_offense(<<~RUBY)
        class Plans::RedrawSubscriber < DomainEvents::AsyncSubscriber
          def handle(event)
            ::Commands::Invoices::Create.call
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{foreign_message("Commands::Invoices::Create", "Plans::RedrawSubscriber", "Plans", "Invoices")}
          end
        end
      RUBY
    end

    it "passes a command of its own domain" do
      expect_no_offenses(<<~RUBY)
        module Bookings
          class ReleaseHoldSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              Commands::Bookings::ReleaseHold.call(booking_id: event.data.fetch(:booking_id))
            end
          end
        end
      RUBY
    end

    it "passes a shared constant directly under the commands namespace" do
      expect_no_offenses(<<~RUBY)
        module Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber
            include Commands::AdminActor
          end
        end
      RUBY
    end

    it "passes a command call outside a subscriber" do
      expect_no_offenses(<<~RUBY)
        module Commands
          module Enrolments
            class Enrol < ApplicationCommand
              def bill
                Commands::Invoices::Create.call
              end
            end
          end
        end
      RUBY
    end
  end

  context "with a namespace that is not a constant" do
    it "passes a self root at the generator's path" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class self::RedrawSubscriber < DomainEvents::AsyncSubscriber; end
        end
      RUBY
    end

    it "names a self root in the place message" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw.rb")
        module Plans
          class self::Redraw < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^ #{place_message("Plans::Redraw")}
        end
      RUBY
    end

    it "reads a self root on an enclosing module" do
      expect_offense(<<~RUBY, "app/subscribers/billing/plans/redraw_subscriber.rb")
        module Billing
          module self::Plans
            class RedrawSubscriber < DomainEvents::AsyncSubscriber; end
                  ^^^^^^^^^^^^^^^^ #{place_message("Billing::Plans::RedrawSubscriber")}
          end
        end
      RUBY
    end

    it "names a top-level class with a self root without a leading separator" do
      expect_offense(<<~RUBY, "app/subscribers/redraw_subscriber.rb")
        class self::RedrawSubscriber < DomainEvents::AsyncSubscriber; end
              ^^^^^^^^^^^^^^^^^^^^^^ #{place_message("RedrawSubscriber")}
      RUBY
    end

    it "names a self root in the base message" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class self::RedrawSubscriber < ApplicationJob; end
                                         ^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "names a self root in the chain message" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class self::RedrawSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              DomainEvents::Publisher.new.publish(DomainEvents::Plan::Redrawn, data: {})
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{chain_message("Plans::RedrawSubscriber")}
            end
          end
        end
      RUBY
    end

    it "names a self root in the foreign command message" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class self::RedrawSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              Commands::Invoices::Create.call(school_id: 1)
              ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{foreign_message("Commands::Invoices::Create", "Plans::RedrawSubscriber", "Plans", "Invoices")}
            end
          end
        end
      RUBY
    end

    it "skips a class under a root that is not a constant" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class foo::RedrawSubscriber < DomainEvents::AsyncSubscriber; end
          class @x::OtherSubscriber < ApplicationJob; end
        end
      RUBY
    end

    it "skips a class whose non-constant root is more than one segment above it" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class foo::Billing::RedrawSubscriber < DomainEvents::AsyncSubscriber; end
        end
      RUBY
    end

    it "reads a self root more than one segment above the class" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class self::Billing::RedrawSubscriber < DomainEvents::AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{place_message("Plans::Billing::RedrawSubscriber")}
        end
      RUBY
    end

    it "skips a class inside a module under a root that is not a constant" do
      expect_no_offenses(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module foo::Plans
          class RedrawSubscriber < DomainEvents::AsyncSubscriber
            def handle(event)
              Commands::Invoices::Create.call(school_id: 1)
            end
          end
        end
      RUBY
    end
  end

  context "with a superclass written with a self root" do
    it "checks a class directly in the namespace as an async subscriber" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < self::AsyncSubscriber; end
                ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::RedrawSubscriber")}
        end
      RUBY
    end

    it "checks a class directly in the namespace as a sync subscriber" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < self::SyncSubscriber; end
                ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::RedrawSubscriber")}
        end
      RUBY
    end

    it "runs the body checks on it" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < self::AsyncSubscriber
                ^^^^^^^^^^^^^^^^ #{place_message("DomainEvents::RedrawSubscriber")}
            def handle(event)
              DomainEvents::Publisher.new.publish(DomainEvents::Plan::Redrawn, data: {})
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{chain_message("DomainEvents::RedrawSubscriber")}
            end
          end
        end
      RUBY
    end

    it "does not read a self superclass one module below the namespace as a base" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/booking/redraw_subscriber.rb")
        module DomainEvents
          module Booking
            class RedrawSubscriber < self::AsyncSubscriber; end
                                     ^^^^^^^^^^^^^^^^^^^^^ #{base_message("DomainEvents::Booking::RedrawSubscriber")}
          end
        end
      RUBY
    end

    it "does not read a self superclass in a compact module as a base" do
      expect_offense(<<~RUBY, "app/subscribers/domain_events/booking/redraw_subscriber.rb")
        module DomainEvents::Booking
          class RedrawSubscriber < self::SyncSubscriber; end
                                   ^^^^^^^^^^^^^^^^^^^^ #{base_message("DomainEvents::Booking::RedrawSubscriber")}
        end
      RUBY
    end

    it "does not read a top-level self superclass as a base" do
      expect_offense(<<~RUBY, "app/subscribers/redraw_subscriber.rb")
        class RedrawSubscriber < self::AsyncSubscriber; end
                                 ^^^^^^^^^^^^^^^^^^^^^ #{base_message("RedrawSubscriber")}
      RUBY
    end

    it "reads a top-level self superclass as a top-level path, so a full base path is the base" do
      expect_offense(<<~RUBY, "app/subscribers/redraw_subscriber.rb")
        class RedrawSubscriber < self::DomainEvents::AsyncSubscriber; end
              ^^^^^^^^^^^^^^^^ #{place_message("RedrawSubscriber")}
      RUBY
    end

    it "skips a root that is neither a constant nor self" do
      expect_no_offenses(<<~RUBY, "app/subscribers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < foo::AsyncSubscriber; end
        end
      RUBY
    end
  end

  context "with a superclass under a root that is neither a constant nor self" do
    [
      "foo::AsyncSubscriber",
      "@x::AsyncSubscriber",
      "foo::Bar::AsyncSubscriber",
      "foo::DomainEvents::AsyncSubscriber"
    ].each do |superclass|
      it "skips the whole class for #{superclass}" do
        expect_no_offenses(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
          module Plans
            class RedrawSubscriber < #{superclass}
              def handle(event)
                Commands::Invoices::Create.call
                DomainEvents::Publisher.new.publish(DomainEvents::Plan::Redrawn, data: {})
              end
            end
          end
        RUBY
      end
    end

    it "still reports a superclass under a leading separator that is not a base" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < ::Other::AsyncSubscriber; end
                                   ^^^^^^^^^^^^^^^^^^^^^^^^ #{base_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end

    it "still reports a superclass that is no constant at all" do
      expect_offense(<<~RUBY, "app/subscribers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < foo; end
                                   ^^^ #{base_message("Plans::RedrawSubscriber")}
        end
      RUBY
    end
  end

  context "with other options" do
    let(:cop_config) do
      {
        "BaseClass" => "Events::Handler",
        "Directory" => "app/handlers",
        "CommandsNamespace" => "Operations"
      }
    end

    it "follows the configured base class, directory and commands namespace" do
      expect_offense(<<~RUBY, "app/handlers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < Events::Handler
            def handle(event)
              Operations::Invoices::Create.call
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{foreign_message("Operations::Invoices::Create", "Plans::RedrawSubscriber", "Plans", "Invoices")}
              Commands::Invoices::Create.call
            end
          end
        end
      RUBY
    end

    it "accepts a list of base classes in BaseClass" do
      cop_config["BaseClass"] = %w[Events::Handler Events::SyncHandler]

      expect_no_offenses(<<~RUBY, "app/handlers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < Events::SyncHandler; end
        end
      RUBY
    end

    it "checks a bare configured base inside its own namespace" do
      expect_offense(<<~RUBY, "app/handlers/events/plans/redraw_subscriber.rb")
        module Events
          module Plans
            class RedrawSubscriber < Handler; end
                  ^^^^^^^^^^^^^^^^ #{place_message("Events::Plans::RedrawSubscriber", directory: "app/handlers")}
          end
        end
      RUBY
    end

    it "reads a self superclass against the configured base's namespace" do
      expect_offense(<<~RUBY, "app/handlers/events/redraw_subscriber.rb")
        module Events
          class RedrawSubscriber < self::Handler; end
                ^^^^^^^^^^^^^^^^ #{place_message("Events::RedrawSubscriber", directory: "app/handlers")}
        end
      RUBY
    end

    it "reports a subscriber placed in the configured base's own namespace" do
      expect_offense(<<~RUBY, "app/handlers/events/redraw_subscriber.rb")
        module Events
          class RedrawSubscriber < Handler; end
                ^^^^^^^^^^^^^^^^ #{place_message("Events::RedrawSubscriber", directory: "app/handlers")}
        end
      RUBY
    end

    it "does not check a bare configured base outside its namespace" do
      expect_offense(<<~RUBY, "app/handlers/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < Handler; end
                                   ^^^^^^^ #{base_message("Plans::RedrawSubscriber", base: "`Events::Handler`")}
        end
      RUBY
    end

    it "does not take the default bare base inside DomainEvents for the configured one" do
      expect_offense(<<~RUBY, "app/handlers/domain_events/redraw_subscriber.rb")
        module DomainEvents
          class RedrawSubscriber < AsyncSubscriber; end
                                   ^^^^^^^^^^^^^^^ #{base_message("DomainEvents::RedrawSubscriber", base: "`Events::Handler`")}
        end
      RUBY
    end

    it "reports the configured place" do
      expect_offense(<<~RUBY, "app/jobs/plans/redraw_subscriber.rb")
        module Plans
          class RedrawSubscriber < Events::Handler; end
                ^^^^^^^^^^^^^^^^ #{place_message("Plans::RedrawSubscriber", directory: "app/handlers")}
        end
      RUBY
    end
  end
end
