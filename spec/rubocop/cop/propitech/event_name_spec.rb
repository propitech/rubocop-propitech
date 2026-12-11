# frozen_string_literal: true

require "spec_helper"
require "rubocop/propitech/plugin"

RSpec.describe RuboCop::Cop::Propitech::EventName, :config do
  def place_message(name, namespace: "DomainEvents")
    format(described_class::MSG_PLACE, name: name, namespace: namespace)
  end

  def tense_message(name)
    format(described_class::MSG_TENSE, name: name, namespace: "DomainEvents")
  end

  it "flags a fact in the present tense" do
    expect_offense(<<~RUBY)
      module DomainEvents
        module Booking
          class Book < Event
                ^^^^ #{tense_message("DomainEvents::Booking::Book")}
          end
        end
      end
    RUBY
  end

  it "flags a present-tense fact written as a compact relative name inside the namespace" do
    expect_offense(<<~RUBY)
      module DomainEvents
        class Booking::Book < Event; end
                       ^^^^ #{tense_message("DomainEvents::Booking::Book")}
      end
    RUBY
  end

  it "flags a present-tense fact in a class nested inside a class" do
    expect_offense(<<~RUBY)
      module DomainEvents
        class Booking
          class Book < Event; end
                ^^^^ #{tense_message("DomainEvents::Booking::Book")}
        end
      end
    RUBY
  end

  it "flags an instruction named as an event" do
    expect_offense(<<~RUBY)
      module DomainEvents
        module Notification
          class SendEmail < Event
                ^^^^^^^^^ #{tense_message("DomainEvents::Notification::SendEmail")}
          end
        end
      end
    RUBY
  end

  it "flags a word ending in -eed that is not a participle" do
    expect_offense(<<~RUBY)
      module DomainEvents
        module Catalogue
          class ProductFeed < Event
                ^^^^^^^^^^^ #{tense_message("DomainEvents::Catalogue::ProductFeed")}
          end
        end
      end
    RUBY
  end

  it "flags a short word ending in -ed" do
    expect_offense(<<~RUBY)
      class DomainEvents::Booking::Red < DomainEvents::Event
                                   ^^^ #{tense_message("DomainEvents::Booking::Red")}
      end
    RUBY
  end

  it "flags an event declared directly under the namespace, with no domain" do
    expect_offense(<<~RUBY)
      module DomainEvents
        class Booked < Event
              ^^^^^^ #{place_message("DomainEvents::Booked")}
        end
      end
    RUBY
  end

  it "flags an event nested one module too deep" do
    expect_offense(<<~RUBY)
      module DomainEvents
        module Booking
          module Drop
            class Booked < Event
                  ^^^^^^ #{place_message("DomainEvents::Booking::Drop::Booked")}
            end
          end
        end
      end
    RUBY
  end

  it "flags an event outside the namespace" do
    expect_offense(<<~RUBY)
      module Bookings
        class Booked < DomainEvents::Event
              ^^^^^^ #{place_message("Bookings::Booked")}
        end
      end
    RUBY
  end

  it "flags an event declared with a top-level path elsewhere" do
    expect_offense(<<~RUBY)
      module DomainEvents
        class ::Booking::Booked < ::DomainEvents::Event
              ^^^^^^^^^^^^^^^^^ #{place_message("Booking::Booked")}
        end
      end
    RUBY
  end

  it "allows a fact in the past tense" do
    expect_no_offenses(<<~RUBY)
      module DomainEvents
        module Booking
          class Booked < Event
          end
        end
      end
    RUBY
  end

  it "allows a compound fact whose last word is in the past tense" do
    expect_no_offenses(<<~RUBY)
      module DomainEvents
        module Plan
          class MigrationRunStateChanged < Event
          end
        end
      end
    RUBY
  end

  it "allows an irregular participle, with or without a prefix" do
    expect_no_offenses(<<~RUBY)
      module DomainEvents
        module Invoice
          class Paid < Event; end
          class Overpaid < Event; end
          class Withdrawn < Event; end
          class LotDrawn < Event; end
          class Reset < Event; end
        end
      end
    RUBY
  end

  it "allows the compact and fully qualified forms" do
    expect_no_offenses(<<~RUBY)
      class DomainEvents::Booking::Booked < DomainEvents::Event; end
      module DomainEvents::Booking
        class Cancelled < ::DomainEvents::Event; end
      end
    RUBY
  end

  it "allows an acronym before the participle" do
    expect_no_offenses(<<~RUBY)
      class DomainEvents::Report::PDFRendered < DomainEvents::Event; end
    RUBY
  end

  it "reads the participle after an acronym, as in PDFSent" do
    expect_no_offenses(<<~RUBY)
      class DomainEvents::Report::PDFSent < DomainEvents::Event; end
    RUBY
  end

  it "reads the participle after a digit, as in Sync2Done" do
    expect_no_offenses(<<~RUBY)
      class DomainEvents::Report::Sync2Done < DomainEvents::Event; end
    RUBY
  end

  it "ignores a bare Event that resolves outside the namespace" do
    expect_no_offenses(<<~RUBY)
      module DomainEvents::Booking
        class Book < Event; end
      end
      class Book < Event; end
    RUBY
  end

  it "ignores a class with another base class" do
    expect_no_offenses(<<~RUBY)
      module DomainEvents
        class Event < RubyEventStore::Event; end
        class Subscriber < ApplicationJob; end
        module Booking
          class Book < ::Event; end
        end
      end
    RUBY
  end

  context "with a namespace that is not a constant" do
    it "names a self root as the scope around it and flags the place" do
      expect_offense(<<~RUBY)
        module DomainEvents
          class self::Booked < Event; end
                ^^^^^^^^^^^^ #{place_message("DomainEvents::Booked")}
        end
      RUBY
    end

    it "names a self root in the tense message without an empty segment" do
      expect_offense(<<~RUBY)
        module DomainEvents
          module Booking
            class self::Book < Event; end
                        ^^^^ #{tense_message("DomainEvents::Booking::Book")}
          end
        end
      RUBY
    end

    it "allows a self root that names a place and a past-tense fact" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          module Booking
            class self::Booked < Event; end
          end
        end
      RUBY
    end

    it "reads a self root on an enclosing module" do
      expect_offense(<<~RUBY)
        module DomainEvents
          module self::Booking
            class Book < Event; end
                  ^^^^ #{tense_message("DomainEvents::Booking::Book")}
            class Booked < Event; end
          end
        end
      RUBY
    end

    it "names a top-level class with a self root without a leading separator" do
      expect_offense(<<~RUBY)
        class self::Booked < DomainEvents::Event; end
              ^^^^^^^^^^^^ #{place_message("Booked")}
      RUBY
    end

    it "skips a class under a root that is not a constant" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          class foo::Booked < Event; end
          class @x::Book < Event; end
        end
      RUBY
    end

    it "skips a class whose non-constant root is more than one segment above it" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          class foo::Booking::Book < Event; end
        end
      RUBY
    end

    it "reads a self root more than one segment above the class" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          class self::Booking::Booked < Event; end
        end
      RUBY
    end

    it "skips a class inside a module under a root that is not a constant" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          module foo::Booking
            class Book < Event; end
          end
        end
      RUBY
    end
  end

  context "with a superclass written with a self root" do
    it "checks a class directly in the namespace like one inheriting a bare Event" do
      expect_offense(<<~RUBY)
        module DomainEvents
          class Booked < self::Event; end
                ^^^^^^ #{place_message("DomainEvents::Booked")}
        end
      RUBY
    end

    it "reads the scope of the class, never an outer one, in a module below the namespace" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          module Booking
            class Booked < self::Event; end
            class Book < self::Event; end
          end
        end
      RUBY
    end

    it "does not read a self superclass in a compact module as the base" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents::Booking
          class Book < self::Event; end
        end
      RUBY
    end

    it "does not read a top-level self superclass as the base" do
      expect_no_offenses("class Book < self::Event; end")
    end

    it "reads a top-level self superclass as a top-level path, so a full base path is the base" do
      expect_offense(<<~RUBY)
        class Book < self::DomainEvents::Event; end
              ^^^^ #{place_message("Book")}
      RUBY
    end

    it "raises no error and reads no base for a root that is neither a constant nor self" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          class Booked < foo::Event; end
          class Fixed < @x::Event; end
        end
      RUBY
    end
  end

  context "with the options overridden" do
    let(:cop_config) do
      {
        "Namespace" => "Events",
        "BaseClass" => "Fact",
        "PastParticiples" => ["dealt"],
        "ParticiplePrefixes" => [],
        "NotPastTense" => ["shed"]
      }
    end

    it "reads a self superclass against the configured namespace and base" do
      expect_offense(<<~RUBY)
        module Events
          class Booked < self::Fact; end
                ^^^^^^ #{place_message("Events::Booked", namespace: "Events")}
        end
      RUBY
    end

    it "does not read the default namespace and base as the configured ones" do
      expect_no_offenses(<<~RUBY)
        module DomainEvents
          class Booked < self::Event; end
        end
      RUBY
    end

    it "flags an event of the configured base class in the wrong place" do
      expect_offense(<<~RUBY)
        module Events
          class Booked < Fact; end
                ^^^^^^ #{place_message("Events::Booked", namespace: "Events")}
        end
      RUBY
    end

    it "flags a word listed as not in the past tense" do
      expect_offense(<<~RUBY)
        class Events::Barn::Shed < Events::Fact; end
                            ^^^^ #{tense_message("Events::Barn::Shed")}
      RUBY
    end

    it "reads the configured participles only" do
      expect_offense(<<~RUBY)
        module Events
          module Cards
            class Dealt < Fact; end
            class Paid < Fact; end
                  ^^^^ #{tense_message("Events::Cards::Paid")}
          end
        end
      RUBY
    end

    it "ignores the default base class it no longer names" do
      expect_no_offenses("class DomainEvents::Booking::Book < DomainEvents::Event; end")
    end
  end
end
