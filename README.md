# rubocop-propitech

Cross-cutting [RuboCop](https://rubocop.org) cops for Propitech Rails apps,
packaged as a [lint_roller](https://github.com/standardrb/lint_roller) plugin.
Domain-specific cops live with their gem (spec-writing cops ship in
`business_logic`); this gem is the home for rules that apply across any
Propitech Rails codebase.

## Cops

### `Propitech/NoViewAssembly`

Keeps data and object assembly out of view templates. A view consumes values an
earlier layer already produced (controller-assigned instance variables, helpers,
ViewComponents, route and i18n helpers, Design tokens); it must not instantiate a
domain, query, or presenter object, run an ActiveRecord query, or capture a
lambda in a local.

Allowed, because they are view-rendering machinery rather than data assembly: a
ViewComponent render target (`*::Component.new`) and a simple_form backing object
(`*Form.new`, which also covers the idiomatic blank form built to render a
dynamic nested-row template). An inline callback lambda (simple_form's
`label_method`, a component's `page_url`) is also fine; only a lambda captured
in a local is flagged.

```erb
<%# bad %>
<% label = SpaceLabel.new(space).to_s %>
<% rows  = Taxon.kind_amenity.order(:name).to_a %>
<% step  = ->(on:) { some_path(on:) } %>

<%# good %>
<%= space_label(space) %>
<%= render Card::Component.new(row: row) %>
<%= link_to t(".prev"), some_path(on: @cursor) %>
```

> **Seed cops.** `Propitech/SeedUsesFactory` and `Propitech/SeedUsesContainer`
> ship in the [`business_logic`](https://github.com/propitech/business_logic)
> gem. Enable them with `plugins: [business_logic]`. `rubocop-propitech` does
> not define them.

### `Propitech/CommentBudget`

Caps a comment run (consecutive lines starting with `#`, ignoring leading
whitespace) at a line budget that depends on what the run sits directly
above. Directly above a class or module definition the budget is
`MaxClassProseLines` (default 1); anywhere else (a constant, a method
definition, another code line, or nothing) the budget is `MaxProseLines`
(default 2). A run passes when it is one of three kinds: a directive (a
magic comment, a shebang, an `annotaterb` schema block, or a line carrying a
`rubocop:`, `reek:` or `brakeman:` marker), a YARDoc usage block, or a run
within the line budget for its position. A YARDoc usage block is an optional
summary (itself capped at the same budget as its position) followed only by
tag lines from YARD's standard set (`@param`, `@return`, `@raise`, `@yield`,
`@yieldparam`, `@yieldreturn`, `@example`, `@see`, `@deprecated`, `@api`,
`@attr`, `@attr_reader`, `@attr_writer`, `@abstract`, `@option`, `@note`,
`@overload`, `@private`, `@todo`, `@since`, `@author`, `@version`), an
indented continuation under any tag, or a bare `#` line anywhere in the
block. A continuation under a tag carries no line-count cap of its own, by design:
the tag it continues is what marks the run as a YARDoc usage block. A
trailing comment on a code line (`foo # bar`) never joins a run,
and a `=begin`/`=end` block comment is outside the cop's scope.

The cop also caps every full-line comment at `MaxCommentLineLength`
characters (default 100), counted from the `#` to the end of the line, so a
paragraph cannot pass the line budget by being squeezed onto one line. A
YARD tag's continuation line counts like any other. A directive line is
exempt, and so is a line whose text is a single token with no spaces, such
as a URL. Each over-long line is reported on its own, with the excess
characters highlighted; there is no autocorrect.

Ships disabled by default; enable it once a repository's comment sweep is
done.

```ruby
# bad
# The vendor's webhook retries with a stale signature after a timeout.
# This handler re-verifies each retry against the cached payload.
class Handler
end

# good
# Re-verifies a retried webhook against the cached payload.
# @param payload [Hash]
def handle_retry(payload); end
```

### `Propitech/EventStoreClientAccess`

Keeps the event store behind the app's `DomainEvents` wrapper, as Rule 5 of
movely's `docs/events.md` asks: code publishes through
`DomainEvents::Publisher`, and `rails_event_store` stays an implementation
detail of the wrapper. The cop flags two things outside the wrapper:

- a top-level constant named in `Namespaces` (default `RubyEventStore` and
  `RailsEventStore`), whatever is nested under it;
- the store client read or replaced through `Rails.configuration` or
  `Rails.application.config`, by an accessor named in `ClientAccessors`
  (default `event_store`).

The wrapper's own files are excluded by the shipped default: the
`app/business_logic/domain_events.rb` module, everything under
`app/business_logic/domain_events/`, `config/initializers/domain_events.rb` and
`spec/support/domain_events.rb`. Nothing else is, routes included: a mount of
the store's browser goes behind the wrapper too. `Publisher` (default
`DomainEvents::Publisher`) is the class the message points to.

```ruby
# bad
Rails.configuration.event_store.publish(event)
raise RubyEventStore::EventNotFound
mount RailsEventStore::Browser, at: "/event_store"

# good
EventPublisher.new(actor: user).publish(DomainEvents::Booking::Booked, data: {booking_id: 1})
DomainEvents.find(event_id)
```

### `Propitech/EventName`

Names each domain event as Rule 2 of movely's `docs/events.md` asks:
`<domain>.<fact>`, with the fact in the past tense. The app derives the name
from the class's place, so a `Booked` class in a `Booking` module under
`DomainEvents` is `booking.booked`. The cop checks each class declared with
`DomainEvents::Event` as its base class, with a bare `Event` read from
inside the `DomainEvents` module, or with `self::Event` written directly in
that module, and flags its name when:

- the class does not sit exactly at `DomainEvents::<Domain>::<Fact>`, which
  the app would refuse when the event is built;
- the last word of `<Fact>` does not read as a past participle.

The past-tense test is the one movely's `domain_event` generator applies: a
word ending in `-ed` longer than three letters, or an irregular participle
from `PastParticiples` (`paid`, `sent`, `drawn` and others), optionally after
a prefix from `ParticiplePrefixes` (`overpaid`, `withdrawn`), except a word
listed in `NotPastTense` (`need`, `feed`, `seed` and others). A name the
generator accepts is never an offence. Only `class` declarations are checked;
an event class built with `Class.new` in a spec is not. A `self` root
(`class self::Booked`) is read as the scope around the class, as Ruby does
inside a class or module (at the top level Ruby refuses it, and the cop reads
a top-level class); a class or an enclosing module under any other root that
is not a constant (`foo::Booked`) is skipped, since its path is unknown. A
`self` superclass (`class Booked < self::Event`) is the scope the class sits
in, so it is the base only directly in `module DomainEvents`. One module
below, in a compact `module DomainEvents::Booking`, or under a root that is
not a constant (`foo::Event`) it is not the base, and the class is not
checked. At the top level (where Ruby refuses it) it reads as a top-level
path: `self::Event` is not the base, while `self::DomainEvents::Event` is.

```ruby
# bad
module DomainEvents
  class Booked < Event; end        # no domain module
  module Booking
    class Book < Event; end        # not in the past tense
  end
end

# good
module DomainEvents
  module Booking
    class Booked < Event; end
  end
end
```

### `Propitech/SubscriberShape`

Keeps each event subscriber in the domain that reacts, as Rules 3 and 4 of
movely's `docs/events.md` ask. A subscriber is a class declared with
`DomainEvents::AsyncSubscriber` (async) or `DomainEvents::SyncSubscriber` (it
runs inside the publisher's transaction) as its base class; every check below
applies to both. Apart from the `self` form described below, the cop
recognises only a direct superclass that names one of the two bases, in full
(`DomainEvents::AsyncSubscriber`, with or without a leading `::`) or by its
last name alone (`AsyncSubscriber`) from inside a `module DomainEvents` that
is a lexical scope of its own. That scope counts when its full path is the
base's namespace, as `Propitech/EventName` reads it: `module DomainEvents;
module Plans; class X < AsyncSubscriber` is checked, while `module Outer; module
DomainEvents`, a compact `module DomainEvents::Plans`,
`class DomainEvents::X < AsyncSubscriber` and `::AsyncSubscriber` are not.
The namespace comes from each `BaseClass` entry, so with
`BaseClass: Events::Handler` a bare `Handler` counts inside `module Events`.
A class whose superclass only shares the last name segment
(`Other::AsyncSubscriber`) is not a subscriber.

A superclass written with a `self` root (`self::AsyncSubscriber`) is also a
base. It is the scope the class sits in, so it is a base only directly in the
base's namespace; one module below it and in a compact module it is not. At
the top level (where Ruby refuses it) it reads as a top-level path:
`self::AsyncSubscriber` is not a base, while
`self::DomainEvents::AsyncSubscriber` is. A superclass under a root that is
neither a constant nor `self` (`foo::AsyncSubscriber`) is skipped, since its
value is known only at run time: the class gets no report.

A `self` root
(`class self::X`) is read as the scope around the class, as Ruby does inside a
class or module (at the top level Ruby refuses it, and the cop reads a
top-level class); a class or an enclosing module under any other root that is
not a constant (`foo::X`) is skipped, since its path is unknown.

A class that inherits a project-defined intermediate base (an
`ApplicationSubscriber` that itself inherits `DomainEvents::AsyncSubscriber`)
is not checked as a subscriber, and gets none of the checks below: not the
place, the command chain, the foreign commands or the published events. The
cop sees one file at a time and cannot follow a base class into another
file, so it does not build a subscriber from one. The same holds for any
class that is not a subscriber by this rule: under `app/subscribers` with a
name ending in `Subscriber` it draws the base-class offense, unless it is
skipped as described above; the offense tells the developer to inherit one of
the two bases directly. Outside that folder it draws nothing.

A subscriber that sits in the base's own namespace, for example `module
DomainEvents; class FooSubscriber < AsyncSubscriber`, is reported as
misplaced, however its base is written: `DomainEvents` is where the base
lives, not a reacting domain.

The cop checks one folder, `app/subscribers` by default, and a file under
`packs/<pack>/app/subscribers/` matches with no pack glob. The cop flags:

- a subscriber that is not named `<Domain>::<Reaction>Subscriber`, or whose
  file is not `app/subscribers/<domain>/<reaction>_subscriber.rb`;
- a class named `...Subscriber` in a file under `app/subscribers/` that does
  not inherit `DomainEvents::AsyncSubscriber` or `DomainEvents::SyncSubscriber`;
- a `publish` call inside a subscriber whose first argument is a
  `DomainEvents::...` class, or whose receiver names a class ending in
  `Publisher` (`DomainEvents::Publisher`, `Bookings::EventPublisher`): chain
  depth is one, so a second hop is a saga planned in its own ticket;
- a reference to `Commands::<Other>::...` inside a subscriber whose top-level
  module is not `<Other>`: the other domain subscribes to the same event
  itself, or the coordination is a planned saga.

A subscriber's domain is its top-level module, and the command domain is the
segment after `Commands`, compared as written: `Plans::RedrawSubscriber` may
call `Commands::Plans::...` and no other command. A subscriber in no domain
module gets the place offence only. Only `class` declarations are checked; a
subscriber built with `Class.new` in a spec is not, and neither is the
subscription line in `config/initializers/domain_events.rb`, where the app
already refuses a class that is not a `DomainEvents::AsyncSubscriber` or a
`DomainEvents::SyncSubscriber`.

```ruby
# bad, in app/subscribers/plans/redraw_subscriber.rb
module Plans
  class RedrawSubscriber < DomainEvents::AsyncSubscriber
    def handle(event)
      Commands::Invoices::Create.call(school_id: event.data.fetch(:school_id))
      DomainEvents::Publisher.new.publish(DomainEvents::Plan::Redrawn, data: {})
    end
  end
end

# good, in app/subscribers/plans/redraw_subscriber.rb
module Plans
  class RedrawSubscriber < DomainEvents::AsyncSubscriber
    def handle(event)
      Commands::Plans::RedrawCatalogue.call(run_id: event.data.fetch(:run_id))
    end
  end
end
```

### `Propitech/FormSignInOutsideAllowList`

Keeps a slow form sign-in helper to the files that test signing in. The cop
flags a call to any method named in `Methods`, with or without a receiver, in
a file that none of the `AllowedPaths` globs matches. Both keys default to an
empty list, so the cop flags nothing until a repository names its helper and
its login-flow files. Paths are globs relative to the project root. Ships
disabled.

```yaml
Propitech/FormSignInOutsideAllowList:
  Enabled: true
  Methods:
    - sign_in_through_form
  AllowedPaths:
    - 'spec/system/users/**/*'
    - 'spec/system/claim_account_spec.rb'
```

```ruby
# bad, in spec/system/schools/members_invite_teacher_spec.rb
before { sign_in_through_form(admin) }

# good, in spec/system/users/sessions_spec.rb
before { sign_in_through_form(user) }
```

### `Propitech/FileOutsideAllowList`

Freezes a directory against new files. The cop reports a file that an
`Include` glob matches and no `AllowedFiles` entry lists, once per file, on its
first line. Anything outside `Include`, and anything in `AllowedFiles`, is
left alone. Both keys default to an empty list, so the cop flags nothing until a
repository names the directory to freeze and the files it already holds. Paths
are globs relative to the project root. Ships disabled.

To keep a new file, add it to `AllowedFiles` with the reason beside it in the
config, or put a `rubocop:disable` comment with the reason on line 1 of the
file, the `frozen_string_literal` comment on line 2, and a matching
`rubocop:enable` comment as the last line. The disable comment has to sit on
line 1 because that is where the offence is reported, and the enable comment
keeps `Lint/MissingCopEnableDirective` quiet. A disable comment after the
magic comment on line 1 would turn it into an ordinary comment, and one on
line 2 does not silence the cop.

```yaml
Propitech/FileOutsideAllowList:
  Enabled: true
  Include:
    - 'spec/system/components/**/*_spec.rb'
  AllowedFiles:
    - 'spec/system/components/old_card_spec.rb'
```

```ruby
# bad, in spec/system/components/new_card_spec.rb
# frozen_string_literal: true

RSpec.describe "New card", type: :system do
end

# good, in spec/system/components/new_card_spec.rb
# rubocop:disable Propitech/FileOutsideAllowList -- tests the drag handle in a real browser
# frozen_string_literal: true

RSpec.describe "New card", type: :system do
end
# rubocop:enable Propitech/FileOutsideAllowList
```

### `Propitech/AuditTagOnExampleGroup`

Keeps an audit tag on the example it audits. The cop flags a symbol named in
`Tags` (or the same name as a `tag: true` metadata key) passed to `describe`,
`context` or `feature`, bare or on `RSpec`: a tag on a group audits every
example inside it. `Tags` defaults to an empty list. Ships disabled.

```yaml
Propitech/AuditTagOnExampleGroup:
  Enabled: true
  Tags:
    - audit_on_pr
```

```ruby
# bad
RSpec.describe "Inviting a teacher", :audit_on_pr, type: :system do
  it "sends the invitation" do; end
end

# good
RSpec.describe "Inviting a teacher", type: :system do
  it "sends the invitation", :audit_on_pr do; end
end
```

### `Propitech/StyleReadInSystemSpec`

Warns about a style or geometry read in a system spec, where the browser
makes it slow and a component or view spec can pin it. The cop flags, inside
the `Include` globs:

- a string argument to `evaluate_script`, `evaluate_async_script` or
  `execute_script` that contains `getComputedStyle` or
  `getBoundingClientRect`. A string or heredoc with `.squish`, `.strip` or
  `.chomp` called on it (`<<~JS.squish`) is read through to the string, and
  the offense is on the whole argument;
- a receiverless call to a method defined in the same file that interpolates
  one of its parameters into a string passed to one of those script methods
  (`def measure(script) = page.evaluate_script("#{script}")`), when a string
  argument, or a string value of a keyword argument, contains one of those names;
- a bare call (no receiver, no arguments) of a method defined with `def` in
  the same file, given to one of those script methods
  (`page.evaluate_script(measure_script)`), when the script the method returns
  contains one of those names. The returned value is the last expression of
  the method body, with `.squish`, `.strip` or `.chomp` read through, and the
  method may sit after the call. The method is the one whose enclosing scope
  holds the call (the nearest, where two example groups define the same name),
  then any argument-less `def` of that name in the file, such as one in a
  `shared_context` the group includes;
- a bare call of a `let` or `let!` block of the same file, given to one of
  those script methods or interpolated into the script, read the same way: the
  value of the block is the script, and the `let` is found by the same lookup
  as a `def` (the nearest enclosing scope first, then any `let` of that name
  in the file);
- the same bare call interpolated into a script string
  (`page.evaluate_script("(#{measure_script})(#{selector.to_json})")`). The
  method's script counts as part of the string, and the offense is on the
  whole argument;
- a call to `native.size` or `native.location`.

The cop sees one file at a time and only a string at the call, with or without
a `.squish`, `.strip` or `.chomp` on it. It does not see a script held in a
constant, in a `let` or method of another file, in `let_it_be` or in
`subject`, and passed by reference
(`page.evaluate_script(MemberCardProbe::LINK)`), and it does not read a call
that has a receiver or arguments. The only way to have such a read checked
is to write the script literal, or a same-file `def` or `let` helper call,
at the call site in the spec.

It reports at warning severity (`Severity: warning`) and ships disabled.
`Include` defaults to `spec/system/**/*`. A read that states an
accessibility requirement, such as a 44 px hit target or a focus ring, may
stay: silence that line with an ordinary `rubocop:disable` comment and put
the reason in it. The cop does not check that a reason is present.

```ruby
# bad
page.evaluate_script("getComputedStyle(el).display")

# good, a hit target
# rubocop:disable Propitech/StyleReadInSystemSpec -- 44 px hit target
page.evaluate_script("document.querySelector('button').getBoundingClientRect().height")
# rubocop:enable Propitech/StyleReadInSystemSpec
```

### `Propitech/UnwaitedAllReadInSystemSpec`

Flags a Capybara `all` or `find_all` call in a system spec whose result is
read at once with `map`, `pluck`, `count`, `size` or `length`, when no option
makes the call wait for the full list. With no `count:`, `minimum:` or
`between:`, Capybara adds `minimum: 1`, so the call returns as soon as one
element is drawn and the read may see a partial list. The call counts on any
receiver or on none, with safe navigation and with a filter block, and an
options-only call (`all(text: "x")`) counts too.

These options clear the call:

- `count:` with any value, `count: 0` included;
- `minimum:` with any value but a literal 0 or 1;
- `between:` with any value but a literal range that starts at 0 or 1 or has
  no start (`..3`).

`maximum:` alone does not clear it, since a partial list already satisfies it.
Neither does a matcher on an earlier line: the cop reads the call alone.

For `map` and `pluck` the message asks for the full expected number in the
`all` call itself, as `count:`. For `count`, `size` and `length` it asks for
`have_css(selector, count: n)` instead of the read.

The cop does not report:

- `all` with no argument (`Member.all.map`), or `all(matcher)`, which no
  listed reader follows;
- a call that forwards its options (`all("li", **options)`), since the cop
  cannot read them;
- a result held in a variable or returned by a helper method, so
  `links = page.all("a")` then `links.map(&:text)` passes although it has the
  same race;
- other readers, such as `flat_map`, `last` and `each`.

It ships disabled, and `Include` defaults to `spec/system/**/*`.

```ruby
# bad
page.all("[role=menuitem]").map(&:text)
page.all("li", minimum: 1).size

# good
page.all("[role=menuitem]", count: 2).map(&:text)
expect(page).to have_css("li", count: 3)
```

### `Propitech/FixedWaitInLockRaceSpec`

Flags a fixed wait on a thread or a queue in a lock-race spec: `join` with a
number (`run.join(5)`), and `pop` with a number for `timeout:`
(`queue.pop(timeout: 10)`), safe navigation included. A loaded machine can
outlast the number, so the spec passes or fails by the speed of the machine.

A wait is reported inside the block of a `describe` or `context`, bare or on
`RSpec`, that is tagged `:lock_race` or `lock_race: true`, at any depth:
nested groups, examples, hooks and `def` helpers included.

The message names the replacement:

- for a run that must not block, `join_unless_blocked`;
- for a run that must block, `wait_for_a_backend_to_block`;
- to wait for a run to end, as a clean-up does, `join` or `value` with no
  number;
- for a queue, `pop(timeout: LockRaces::POLL_SECONDS)` in a loop, until the
  proc from `after_the_watched_limit` returns true.

The method and constant names come from movely's `LockRaces` module
(`spec/support/lock_races.rb`), so a rename there needs the same rename in the
cop's messages.

The cop does not report:

- a wait outside every tagged group, such as a top-level helper or an untagged
  sibling group, or one in an example that alone carries the tag;
- a limit that is not an integer or float literal written as the argument
  itself. A constant, a variable or a method call passes, so a fixed wait
  written as `5.seconds` or `5 * 60`, or held in a constant or a variable,
  passes too;
- `Queue#shift` and `Queue#deq`, which take the same `timeout:` as `pop`.

It ships disabled, and `Include` defaults to `spec/**/*` and
`packs/*/spec/**/*`.

```ruby
# bad, in a group tagged :lock_race
held.pop(timeout: 10)
run.join(5)

# good
expired = after_the_watched_limit
until held.pop(timeout: LockRaces::POLL_SECONDS)
  raise "the delivery never took the lock" if expired.call
end
join_unless_blocked(run) # a run that must not block
run.join # to wait for a run to end
wait_for_a_backend_to_block # a run that must block
```

### `Propitech/SessionAtClockRelativeTime`

Flags a session built at a clock-relative time. An `Occurrence` validates
`:closed_weekday` and Sunday is closed, so a spec that builds a session at
`2.hours.from_now` or `1.day.ago` fails ("Starts at falls on a day the school
is closed") whenever it runs next to a closed day, such as `1.day.ago` on a
Monday. The cop checks `create`, `build`, `build_stubbed`, `create_list` and
`build_list`, bare or on `FactoryBot`, whose first argument is a factory named
in `Factories`, and reports a `starts_at:` or `ends_at:` value in which any of
these appears:

- `ago`, `from_now`, `since` or `until` on a duration, with no argument
  (`2.hours.from_now`, `1.day.ago`, `3.days.since`; `1.day.ago(fixed_time)`
  counts from the given time and is left alone);
- `Time`, `DateTime` or `Date` read with `current`, `now`, `today`,
  `yesterday` or `tomorrow`, and `Time.zone.now` or `Time.zone.today`;
- a bare `yesterday`;
- a bare `now`, where the file defines it from the clock, as
  `let(:now) { Time.current }` or `def now = Time.current`. A `now` built
  from an open-day helper or a fixed date does not count.

Arithmetic on such a form (`Time.current + 1.hour`, `Date.current - 1`) is
reported too. The cop leaves a call inside a `travel_to` block and a value that
uses `open_days_from_now`, `open_days_ago`, `open_day_on_or_after`,
`open_day_on_or_before` or `open_day_noon`.

An example or group tagged `:open_day` (bare, or as `open_day: true`) makes
only today an open day. Inside one, an hour or minute offset
(`2.hours.from_now`) is left alone, but a whole number of days is still
reported:

- `N.day`, `N.days`, `N.week` or `N.weeks` (not `0`) with `ago`, `from_now`,
  `since` or `until`, or added to or taken from a clock read
  (`Time.current + 2.days`); a `.change(hour:)`, `.noon` or `.beginning_of_day`
  on it still counts;
- `Date.tomorrow`, `Date.yesterday` and `Time.current.tomorrow`;
- `Date.current` plus or minus an integer.

The cop follows a `let(:name) { ... }` of the same file (the nearest enclosing
group that defines it) and a local variable assigned earlier in the same block
into `starts_at:` or `ends_at:`, one level deep: `starts_at: start` after
`start = 2.hours.ago` is reported, once, on the value in the factory call. A
name inside that definition is not followed, and neither is a method call, so a
factory called through a helper method is not reported.

`Factories` defaults to `occurrence`. The cop ships disabled with
`Include: spec/**/*`; an app enables it.

```yaml
Propitech/SessionAtClockRelativeTime:
  Enabled: true
  Factories:
    - occurrence
```

```ruby
# bad
create(:occurrence, starts_at: 2.hours.from_now)
create(:occurrence, starts_at: Date.yesterday.noon)
let(:session_start) { 2.hours.from_now }
create(:occurrence, starts_at: session_start)
it "lists them", :open_day do
  create(:occurrence, starts_at: 2.days.from_now)
end

# good
create(:occurrence, starts_at: open_days_from_now(2))
it "lists today's sessions", :open_day do
  create(:occurrence, starts_at: 2.hours.from_now)
end
```

### `Propitech/FixedDateWithoutFrozenClock`

Flags a fixed date or time built from literals inside an example or group that
does not freeze the clock. Such an example compares the date with the real
clock: it passes until that date passes, then fails on every pull request,
whatever the pull request changed. The cop reports:

- `Date.new`, `Date.civil`, `DateTime.new`, `DateTime.civil`, `Time.new`,
  `Time.local`, `Time.utc`, `Time.gm`, `Time.mktime` or `Time.zone.local`
  whose first argument is an integer literal, so `Date.new(2026, 11, day)`
  counts too;
- `Time.at` or `Time.zone.at` with a number literal;
- `parse`, `iso8601` or `strptime` on `Date`, `DateTime`, `Time` or
  `Time.zone`, and `to_date`, `to_time`, `to_datetime` or `in_time_zone` on a
  string, where the string literal holds a four-digit year. A string with no
  year (`Time.zone.parse("9:00")`) is read against today and is left alone.

The clock is frozen for an example when the example, or a group around it in
the same file:

- is tagged with a name in `FreezingMetadata` (default `freeze_time`) given a
  time, such as `freeze_time: Time.zone.local(2026, 11, 2)` or a variable: any
  value but a literal `true`, `false` or `nil`;
- has a `before`, `prepend_before` or `append_before` hook that calls
  `travel_to` without a block, or an `around` hook whose `travel_to` runs the
  example (`travel_to(time, &example)`, or a block that calls `example.run`);
- calls `include_context` with a name in `FreezingSharedContexts`, a list
  that is empty by default;
- calls `travel_to` without a block in its own body.

A `travel_to` block freezes only its body, so one inside a `before` hook
travels back before the example runs and does not freeze the group. A bare
`freeze_time` call never counts, in a hook or in an example: it pins the
moving now, so a fixed date compared with it still expires. `:open_day` does
not count for the same reason: an app's `:open_day` hook travels to noon on an
open day that moves with the real date. A bare `:freeze_time` tag and
`freeze_time: true` do not count either: RSpec stores the bare tag as `true`,
so a hook that travels to the tag's value has no time to travel to
(`travel_to(true)` raises). A hook in a sibling group does not count, and a
shared example group is read on its own: it is reported unless it freezes the
clock itself. A date outside any example or group (a factory, a support
module, a top-level constant) is not checked.

The freeze itself is never reported: an argument of `travel_to` and a value of
freezing metadata. The cop does not follow a name, so a date in a `let`, a
local or a helper that reaches `travel_to` by name (`travel_to(closes_at)`,
`run_at(Date.new(2026, 7, 8), 9)`) is reported; freeze the group instead.

The cop reads the freeze of the group, not the hook the date sits in. A
`freeze_time:` hook that wraps each example in `travel_to` runs around the
example only, so `before_all` and `let_it_be` run on the real clock even under
a frozen group. A literal date has the same value wherever it is built, so the
cop leaves a fixed date in `before_all` or `let_it_be` under a frozen group
alone; what it compares against is the example's clock. Anything else
`before_all` builds from the clock (`Date.current`, a factory default) still
reads the real date.

The one exception is the metadata named in `RealClockMetadata` (default
`real_clock`) on an example or group, with the reason as a non-empty string.
It covers its own level only. On an example it covers that example's body. On
a group it covers the dates the group defines itself: its `let`, `let!`,
`let_it_be` and `subject`, its hooks (`before`, `after`, `around`,
`before_all` and the like) and its `def` helpers. It never covers a literal
inside a nested example or in a nested group's own definitions: each of those
needs its own tag or a freeze. A block given to `it_behaves_like` or
`it_should_behave_like` runs as a nested group, so it is not covered either;
a block given to `include_examples` or `include_context` runs in the current
group and is. The cop reports the tag itself, without letting anything
through, where it is bare or its value is not a non-empty string. It serves
two cases:

- a time that is never compared with now, such as a formatting check or a
  pure function of the date it is given:
  `real_clock: "never compared with now"`;
- a backlog group not yet fixed, tagged with a reason that names the
  follow-up ticket: `real_clock: "<follow-up ticket> freezes it"`. The cop
  keeps checking every new example, in that group too.

The exception is never a `rubocop:disable` comment, and the cop's own message
never suggests one. RuboCop's standard `Exclude` also works, but it stops the
cop for a whole file, so it is not the recommended path.

The cop ships disabled with `Include: spec/**/*`; an app enables it.

```yaml
Propitech/FixedDateWithoutFrozenClock:
  Enabled: true
  FreezingMetadata:
    - freeze_time
  FreezingSharedContexts: []
  RealClockMetadata: real_clock
```

```ruby
# bad
it "lists the November sessions" do
  create(:occurrence, starts_at: Time.zone.local(2026, 11, 3, 10))
  expect(page).to have_text("Upcoming")
end

# good
it "lists the November sessions", freeze_time: Time.zone.local(2026, 11, 2) do
  create(:occurrence, starts_at: Time.zone.local(2026, 11, 3, 10))
  expect(page).to have_text("Upcoming")
end
describe "the November sessions" do
  before { travel_to(Time.zone.local(2026, 11, 2)) }
end
it "prints the date", real_clock: "formatting only, never compared with now" do
  expect(format_date(Date.new(2026, 11, 3))).to eq("3 Nov 2026")
end
```

## Installation

Add the gem to the lint group of your `Gemfile`:

```ruby
group :development, :test do
  gem "rubocop-propitech", github: "propitech/rubocop-propitech", require: false
end
```

Requiring the gem never pulls RuboCop itself into the load path: the `Plugin`
constant autoloads, and RuboCop's own plugin loader only references it once a
consuming repo lists `rubocop-propitech` under `plugins:`.

## Usage

Enable the plugin once, in `.rubocop.yml`:

```yaml
# .rubocop.yml
plugins:
  - rubocop-propitech
```

`Propitech/NoViewAssembly` lints the Ruby in ERB. Plain `rubocop` never
enumerates `.erb` files, so the cop runs through
[erb_lint](https://github.com/Shopify/erb_lint)'s `Rubocop` linter. Point
erb_lint's own config at the RuboCop config above, and let the cop's shipped
default scope it to `app/views`:

```yaml
# .erb-lint.yml
linters:
  Rubocop:
    enabled: true
    rubocop_config:
      inherit_from:
        - .rubocop.yml
```

Because `Propitech/NoViewAssembly` is scoped to `app/views/**`, it stays inert
under a plain `rubocop` run over the rest of the tree.

`Propitech/CommentBudget` ships disabled and runs under plain `rubocop` once a
repository turns it on in the same `.rubocop.yml`:

```yaml
Propitech/CommentBudget:
  Enabled: true
```

`MaxProseLines`, `MaxClassProseLines` and `MaxCommentLineLength` are optional
overrides of its three defaults.

`Propitech/EventStoreClientAccess` ships enabled and runs under plain
`rubocop`. A repository whose wrapper lives elsewhere overrides its `Exclude`
list, and `Namespaces`, `ClientAccessors` and `Publisher` in the same way.

`Propitech/EventName` ships enabled and runs under plain `rubocop`. `Namespace`
and `BaseClass` name where the app's events live, and `PastParticiples`,
`ParticiplePrefixes` and `NotPastTense` follow the app's generator if it
changes its word lists.

`Propitech/SubscriberShape` ships enabled and runs under plain `rubocop`.
`BaseClass` (one name or a list, defaulting to `DomainEvents::AsyncSubscriber`
and `DomainEvents::SyncSubscriber`), `Directory` (defaulting to
`app/subscribers`) and `NameSuffix` name the app's subscriber bases and where
subscribers live; an app that still inherits `DomainEvents::Subscriber` sets
`BaseClass` itself. `CommandsNamespace` names the module that holds each
domain's commands, and `EventNamespace`, `Publisher` and `PublishMethods` the
publish call it treats as a chain.

`Propitech/FormSignInOutsideAllowList`, `Propitech/AuditTagOnExampleGroup`,
`Propitech/StyleReadInSystemSpec` and `Propitech/FileOutsideAllowList` ship
disabled, and the first, second and fourth flag nothing until `Methods`, `Tags`
or `Include` names what to look for. A repository turns each on in
its `.rubocop.yml` with the keys described above.

`Propitech/UnwaitedAllReadInSystemSpec` ships disabled too, scoped to
`spec/system/**/*`, and needs no other key:

```yaml
Propitech/UnwaitedAllReadInSystemSpec:
  Enabled: true
```

`Propitech/FixedWaitInLockRaceSpec` ships disabled as well, with `Include`
covering `spec/**/*` and `packs/*/spec/**/*`, and needs no other key:

```yaml
Propitech/FixedWaitInLockRaceSpec:
  Enabled: true
```

## Development

```bash
bundle install
bundle exec rake   # rubocop + rspec
```

## License

Released under the [MIT License](LICENSE.txt).
