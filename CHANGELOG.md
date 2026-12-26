# Changelog

## [Unreleased]

## [0.18.1]

- The offense messages of `Propitech/EventName`,
  `Propitech/EventStoreClientAccess` and `Propitech/SubscriberShape` no longer
  end by citing a numbered rule of movely's events page, which is deleted. Each
  message states its rule by itself. No cop changes what it reports.

## [0.18.0]

- Add `Propitech/FixedWaitInLockRaceSpec`, which flags `join` with a number,
  and `pop` with a number for `timeout:`, inside a `describe` or `context`
  tagged `:lock_race`. It ships disabled, with `Include` set to `spec/**/*`
  and `packs/*/spec/**/*`, so a consumer's bump raises no offense until the
  consumer enables it.

## [0.17.0]

- Add `Propitech/UnwaitedAllReadInSystemSpec`, which flags an `all` or
  `find_all` call in a system spec that is read at once with `map`, `pluck`,
  `count`, `size` or `length` and has no `count:`, or `minimum:` or `between:`
  that waits for two or more elements. It ships disabled, so a consumer's bump
  raises no offense until the consumer enables it.

## [0.16.3]

- Make `Propitech/SubscriberShape` skip a class in `app/subscribers` whose
  name ends in `Subscriber` when its superclass is written under a root that
  is neither a constant nor `self` (`foo::AsyncSubscriber`,
  `@x::AsyncSubscriber`, `foo::Bar::AsyncSubscriber`): the superclass's value
  is known only at run time, as for a namespace under such a root. Before, it
  was reported for not inheriting a base. A superclass under a constant root
  (`Other::AsyncSubscriber`, `::Other::AsyncSubscriber`) and a `self`-rooted
  one that is not a base are still reported. A consumer's bump can therefore
  drop an offense on a class that inherits a superclass under such a root.

## [0.16.2]

- Make `Propitech/EventName` and `Propitech/SubscriberShape` recognise a
  superclass written with a `self` root: `self::Event`, `self::AsyncSubscriber`
  and `self::SyncSubscriber`. Such a superclass is the scope the class sits
  in, so it is the base only directly inside the base's namespace
  (`module DomainEvents`): the class is then checked like one that inherits
  `Event` or `AsyncSubscriber`. One module below the namespace, in a compact
  `module DomainEvents::Booking`, or under a root that is not a constant
  (`foo::Event`) it is not the base, and the cop raises no error. At the top
  level (where Ruby refuses it) it reads as a top-level path: `self::Event`
  is not the base, while `self::DomainEvents::Event` is. Before, none of
  these forms was recognised. A consumer's bump can therefore raise offenses
  on a class that inherits a `self` superclass directly in the namespace.

## [0.16.1]

- Make `Propitech/EventName` and `Propitech/SubscriberShape` read a class or
  an enclosing module written with a `self` root. `class self::Booked` inside
  `module DomainEvents` is `DomainEvents::Booked`, as in Ruby, so it gets the
  offense that name earns; before, the path held an empty segment and a
  message named `DomainEvents::::Booked`. A class or an enclosing module under
  any other root that is not a constant (`foo::Booked`, `@x::Booked`) is now
  skipped, since its path is unknown. A consumer's bump can therefore raise an
  offense on a `self::` class that was reported under a wrong name or passed
  unread, and drop one on a class under another dynamic root.

## [0.16.0]

- Make `Propitech/SubscriberShape` recognise a subscriber base written
  relative to its namespace. `class X < AsyncSubscriber` (or `SyncSubscriber`)
  inside a `module DomainEvents` that is a lexical scope of its own is checked
  like a class naming `DomainEvents::AsyncSubscriber`. The namespace comes from
  each `BaseClass` entry, as in `Propitech/EventName`. A scope that only
  contains the module (`module Outer; module DomainEvents`), a compact
  `module DomainEvents::Plans`, `class DomainEvents::X < AsyncSubscriber` and
  `::AsyncSubscriber` are not recognised, and neither is a superclass that only
  shares the last name segment (`Other::AsyncSubscriber`). A subscriber whose
  domain is the base's own namespace (`DomainEvents`) is now reported as
  misplaced, written with a full or a relative base. A consumer's bump can
  therefore raise new offenses on classes written with a relative base, and on
  subscribers under a folder named for the event namespace, such as
  `app/subscribers/domain_events/`, which passed before.
- Say plainly in the README that a class inheriting a project-defined
  intermediate base is not checked as a subscriber, and why: the cop sees one
  file at a time. Under `app/subscribers` with a `Subscriber` suffix it keeps
  the base-class offense, and elsewhere it draws none. A spec pins both.

## [0.15.0]

- Make `Propitech/SubscriberShape` check one folder, `app/subscribers`, with
  `DomainEvents::AsyncSubscriber` and `DomainEvents::SyncSubscriber` as its
  two bases. The `Directory` default changes from `app/jobs` to
  `app/subscribers`, and the `BaseClass` default from `DomainEvents::Subscriber`
  and `DomainEvents::SyncSubscriber` to `DomainEvents::AsyncSubscriber` and
  `DomainEvents::SyncSubscriber`. A file under `packs/<pack>/app/subscribers/`
  matches with no pack glob. A subscriber inherits one of the two bases
  directly; a class that inherits a subclass of a base is not seen as a
  subscriber. The name, no-publish and own-domain-command checks are
  unchanged for both bases, and the placement message now names
  `app/subscribers/<domain>/<reaction>_subscriber.rb`. An app that has not
  renamed its base class or moved its subscribers sets `BaseClass` and
  `Directory` itself, for example `BaseClass: [DomainEvents::Subscriber,
  DomainEvents::SyncSubscriber]` and `Directory: app/jobs`.

## [0.14.1]

- Teach `Propitech/StyleReadInSystemSpec` to read a script that a `let` or
  `let!` block of the same file returns. A bare call of it (no receiver, no
  arguments) given to `evaluate_script`, or interpolated into the script
  string, is checked like a direct script, and the offense is on the whole
  argument. The lookup is the one for a `def` helper: the `let` of the nearest
  enclosing scope first, then any `let` of that name in the file. This
  supersedes 0.11.3's note that a `let` helper is not read. `let_it_be`,
  `subject`, a constant and a method of another file are still not read.

## [0.14.0]

- Accept `DomainEvents::SyncSubscriber` as a subscriber base in
  `Propitech/SubscriberShape`. `BaseClass` now takes one name or a list and
  defaults to `DomainEvents::Subscriber` and `DomainEvents::SyncSubscriber`,
  so a `*Subscriber` class under `app/jobs/` inheriting either one passes and
  gets the same placement, chain-depth and foreign-command checks. A class
  with any other base is still flagged, and its message now names both
  bases. A config that sets `BaseClass` to one string keeps working.

## [0.13.0]

- Narrow `real_clock: "<reason>"` in `Propitech/FixedDateWithoutFrozenClock`
  to the level that carries it. On an example it covers that example's body;
  on a group it covers the dates the group defines itself: its `let`, `let!`,
  `let_it_be`, `subject`, hooks and `def` helpers. It no longer covers a
  literal inside a nested example or in a nested group's own definitions, so
  a backlog tag on an outer group stops hiding new examples written under it.
  Each nested example or group needs its own tag or a freeze. A block given
  to `it_behaves_like` or `it_should_behave_like` runs as a nested group and
  is not covered; one given to `include_examples` or `include_context` runs
  in the current group and is.
- Stop counting a bare `:freeze_time` tag, or `freeze_time: true`, as a
  freeze in `Propitech/FixedDateWithoutFrozenClock`. RSpec stores the bare
  tag as `true`, so a hook that travels to the tag's value calls
  `travel_to(true)` and raises. A name in `FreezingMetadata` now freezes only
  with a value other than a literal `true`, `false` or `nil`, such as
  `freeze_time: Time.zone.local(...)` or a variable. The offense message now
  says to give the clock a fixed time.

## [0.12.0]

- Add `Propitech/FixedDateWithoutFrozenClock`, shipping disabled with
  `Include: spec/**/*`. It flags a fixed date or time built from literals
  (`Date.new(2026, 11, 3)`, `Time.zone.local(...)`, `Time.utc(...)`, or
  `Time.zone.parse` and the like on a string that holds a year) inside an
  example or group that does not freeze the clock: such an example passes
  until that date passes, then fails on every pull request. A group freezes
  the clock with metadata named in `FreezingMetadata` (default `freeze_time`),
  a `before` hook that calls `travel_to` without a block, an `around` hook
  whose `travel_to` runs the example, or a shared context named in
  `FreezingSharedContexts`. A `travel_to` block freezes only its body, and
  neither a bare `freeze_time` nor `:open_day` freezes, since both pin a now
  that moves with the real date. The argument of `travel_to` and the value of
  freezing metadata are never reported. The one exception is
  `real_clock: "<reason>"` metadata (`RealClockMetadata`) on an example or
  group, for a time never compared with now or a backlog group; the tag
  without a reason is reported.

## [0.11.3]

- Teach `Propitech/StyleReadInSystemSpec` to read a script that a method
  defined with `def` in the same file returns. A bare call of it (no receiver,
  no arguments) given to `evaluate_script`, or interpolated into the script
  string, is checked like a direct script, using the last expression of the
  method body, and the offense is on the whole argument. A `let` helper, a
  constant and a method of another file are still not read.

## [0.11.2]

- Teach `Propitech/StyleReadInSystemSpec` to read through `.squish`, `.strip`
  and `.chomp` called on a script. A heredoc or string such as
  `<<~JS.squish` passed to `evaluate_script` is now checked like a direct
  script, and the offense is on the whole argument.

## [0.11.1]

- Teach `Propitech/SessionAtClockRelativeTime` to read `:open_day` as covering
  today only. Inside an example or group tagged `:open_day`, an hour or minute
  offset stays allowed, but a whole number of days (`2.days.from_now`,
  `Time.current + 1.week`, `Date.tomorrow`, `Time.current.tomorrow`,
  `Date.current + 2`) is now reported. `0.days` is not a step.
- Teach the cop to follow a `let(:name) { ... }` of the same file and a local
  variable assigned in the same block into `starts_at:` or `ends_at:`, one
  level deep, and to read a bare `now` as the clock where the file defines it
  from the clock (`let(:now) { Time.current }`). It reports once, on the value
  in the factory call.

## [0.11.0]

- Add `Propitech/SessionAtClockRelativeTime`, shipping disabled with
  `Include: spec/**/*`. It flags a `create`, `build`, `build_stubbed`,
  `create_list` or `build_list` of a factory named in `Factories` (default
  `occurrence`) whose `starts_at:` or `ends_at:` is built from the clock:
  `ago`, `from_now`, `since` or `until` on a duration with no argument,
  `Time.current`, `Time.now`, `Time.zone.now`, `Date.current`,
  `Date.yesterday` and the like, or a bare `yesterday`, also inside arithmetic. A session built that way fails
  when the suite runs next to a closed day, for example `1.day.ago` on a
  Monday. The cop leaves a call inside an example or group tagged `:open_day`,
  inside a `travel_to` block, or built from `open_days_from_now`,
  `open_days_ago`, `open_day_on_or_after`, `open_day_on_or_before` or
  `open_day_noon`. It does not follow a local variable, a `let` name or a
  method call.

## [0.10.0]

- Add `Propitech/FileOutsideAllowList`, shipping disabled, to freeze a
  directory against new files. It reports a file that an `Include` glob matches
  and no `AllowedFiles` entry lists, once, on its first line. A file is kept by
  listing it in `AllowedFiles` or by a `rubocop:disable` comment with the reason
  on line 1, the `frozen_string_literal` comment on line 2 and a matching
  `rubocop:enable` comment as the last line. The gem names no path by default.

## [0.9.1]

- `Propitech/StyleReadInSystemSpec` now follows a helper. A method defined in the
  same spec file that interpolates one of its parameters into a string passed to
  `evaluate_script`, `evaluate_async_script` or `execute_script` has the strings
  given to a receiverless call of it checked like a direct script, so
  `measure("...getBoundingClientRect()...")` is reported on that argument; a
  string value of a keyword argument is checked too. The cop sees one file at a
  time and only a string at the call, so it still does not see a script held
  in a constant or a method of another file and passed by reference, such as
  `evaluate_script(MemberCardProbe::LINK)`. The only way to have such a read
  checked is to write the script literal, or a same-file helper call, at the
  call site in the spec.

## [0.9.0]

- Add three spec cops, each shipping disabled and driven by configuration.
  `Propitech/FormSignInOutsideAllowList` flags a call to a method named in
  `Methods` in a file outside the `AllowedPaths` globs.
  `Propitech/AuditTagOnExampleGroup` flags a symbol named in `Tags` on
  `describe`, `context`, `feature` or `RSpec.describe` rather than on an
  example. `Propitech/StyleReadInSystemSpec` warns about a
  `getComputedStyle` or `getBoundingClientRect` string passed to
  `evaluate_script`, `evaluate_async_script` or `execute_script`, and about
  `native.size` and `native.location`, under `Include`; a
  `rubocop:disable` comment with the reason silences a read that states an
  accessibility requirement. No autocorrect.

## [0.8.0]

- Add `Propitech/SubscriberShape`: keep each event subscriber in the domain
  that reacts (Rules 3 and 4 of movely's `docs/events.md`). A class inheriting
  `DomainEvents::Subscriber` is an offence unless it is named
  `<Domain>::<Reaction>Subscriber` in `app/jobs/<domain>/<reaction>_subscriber.rb`,
  and so is a class named `...Subscriber` under `app/jobs/` that does not
  inherit it. Inside a subscriber, publishing an event is an offence (chain
  depth is one), and so is a reference to `Commands::<Other>::...` when
  `<Other>` is not the subscriber's top-level module. `BaseClass`,
  `Directory`, `NameSuffix`, `CommandsNamespace`, `EventNamespace`,
  `Publisher` and `PublishMethods` are options. Ships enabled; no
  autocorrect.

## [0.7.0]

- Add `Propitech/EventName`: name each domain event `<domain>.<fact>` with the
  fact in the past tense (Rule 2 of movely's `docs/events.md`). A class whose
  base class is `DomainEvents::Event` (or a bare `Event` read from inside the
  `DomainEvents` module) is an offence unless it sits at
  `DomainEvents::<Domain>::<Fact>` and the last word of `<Fact>` reads as a
  past participle. The past-tense test is the one movely's `domain_event`
  generator applies, so a name the generator accepts is never an offence.
  `Namespace`, `BaseClass`, `PastParticiples`, `ParticiplePrefixes` and
  `NotPastTense` are options. Ships enabled; no autocorrect.

## [0.6.0]

- Add `Propitech/EventStoreClientAccess`: keep the event store behind the
  app's `DomainEvents` wrapper (Rule 5 of movely's `docs/events.md`). Flags a
  top-level `RubyEventStore` or `RailsEventStore` constant, and the store
  client read or replaced through `Rails.configuration.event_store` or
  `Rails.application.config.event_store`, outside the wrapper's module, its
  directory, its initializer and its spec support. Routes are not excluded.
  `Namespaces`, `ClientAccessors` and `Publisher` are options. Ships enabled;
  no autocorrect.

## [0.5.0]

- `Propitech/CommentBudget` caps each full-line comment at
  `MaxCommentLineLength` characters (default 100), counted from the `#` with
  leading indentation excluded. A run budget counts lines, so a paragraph
  squeezed onto one long line used to pass it; each over-long line is now
  reported at its own position, separately from the run budget. A directive
  line (a magic comment, a shebang, an `annotaterb` schema line, a `rubocop:`,
  `reek:` or `brakeman:` marker) and a line holding a single token such as a
  URL are exempt. No autocorrect.

## [0.4.0]

- Add `Propitech/CommentBudget`: cap a comment run at `MaxClassProseLines`
  (default 1) directly above a class or module, `MaxProseLines` (default 2)
  elsewhere. A directive, a YARDoc usage block, or a run within the budget
  for its position passes; ships disabled by default so a repository can
  sweep its comments before enabling it.
- Raise `required_ruby_version` to `>= 3.4`. CI runs a single Ruby 3.4 job on
  the self-hosted fleet, whose runner image carries 3.4.9; support for 3.3 is
  unverified and the gemspec excludes it.

## [0.3.0]

- Remove `Propitech/SeedUsesFactory`. The cop now ships in the `business_logic`
  gem (enable with `plugins: [business_logic]`) alongside its companion
  `Propitech/SeedUsesContainer`, which is the single home for the
  seed-authoring rules. Loading both plugins would otherwise define the cop
  twice. Repos that want the seed cops should add the `business_logic` plugin;
  `rubocop-propitech` keeps the view-layer cop (`Propitech/NoViewAssembly`).

## [0.2.0]

- Add `Propitech/SeedUsesFactory`: enforce that seed data is built with
  FactoryBot factories and traits. Flags a hand-rolled model create (a constant
  receiver `.create` / `.create!`, allowing `FactoryBot.create` /
  `FactoryGirl.create`) and a `Commands::…` business-logic command invocation,
  scoped to `db/seeds.rb` and `db/seeds/**/*.rb`.

## [0.1.0]

- Initial release.
- Add `Propitech/NoViewAssembly`: keep data or object assembly out of view
  templates. Flags instantiating a non-`Component` / non-`Form` constant,
  running an ActiveRecord query, or capturing a lambda in a local, inside
  `app/views`. Reached through erb_lint's Rubocop linter so it lints ERB.
