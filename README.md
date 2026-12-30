# rubocop-propitech

[RuboCop](https://rubocop.org) cops for Propitech's Rails apps. They check
views, comments, domain events and specs. Install the gem, turn it on, then add
the cops your app needs from [the list](#cops).

It needs Ruby 3.4 and RuboCop 1.72, or later versions.

## Install

Add the gem to your `Gemfile` and run `bundle install`:

```ruby
group :development, :test do
  gem "rubocop-propitech", github: "propitech/rubocop-propitech", require: false
end
```

## Turn it on

List the plugin in `.rubocop.yml`, then run `bundle exec rubocop`:

```yaml
plugins:
  - rubocop-propitech
```

Four cops are now on, though the one for views needs
[another step](#check-your-views). Turn on any other cop by its name:

```yaml
Propitech/UnwaitedAllReadInSystemSpec:
  Enabled: true
  Include:
    - 'spec/system/**/*'
    - 'packs/*/spec/system/**/*'
```

A list you set in `.rubocop.yml` replaces the default one, unless your
`inherit_mode` merges them. So repeat the default entries you still want. Most
default `Include` lists miss `packs/`, and an app with packs has to add it as
above. The defaults are in [`config/default.yml`](config/default.yml).

### Check your views

`rubocop` doesn't read `.erb` files, so `Propitech/NoViewAssembly` runs through
[erb_lint](https://github.com/Shopify/erb_lint).

1. Add it to the same group of your `Gemfile`, and run `bundle install`:

   ```ruby
   gem "erb_lint", require: false
   ```

2. Create `.erb_lint.yml`:

   ```yaml
   linters:
     Rubocop:
       enabled: true
       only:
         - Propitech/NoViewAssembly
       rubocop_config:
         inherit_from:
           - .rubocop.yml
   ```

3. Run it:

   ```bash
   bundle exec erb_lint --lint-all
   ```

If your erb_lint already runs other RuboCop cops, leave out `only`. Then turn
off the cops that movely's `.erb_lint.yml` turns off under `rubocop_config`.
When another cop can correct a tag, erb_lint doesn't report this one there.

## Cops

| Cop | What it refuses | On by default | Set first |
| --- | --- | --- | --- |
| [`Propitech/NoViewAssembly`](#propitechnoviewassembly) | building objects or running queries in a view | yes | [erb_lint](#check-your-views) |
| [`Propitech/EventStoreClientAccess`](#propitecheventstoreclientaccess) | using the event store directly | yes | |
| [`Propitech/EventName`](#propitecheventname) | a domain event in the wrong place, or not in the past tense | yes | |
| [`Propitech/SubscriberShape`](#propitechsubscribershape) | an event subscriber in the wrong place, or one that does another domain's work | yes | |
| [`Propitech/CommentBudget`](#propitechcommentbudget) | a comment that is too long | no | |
| [`Propitech/FormSignInOutsideAllowList`](#propitechformsigninoutsideallowlist) | signing in through the form in a spec that doesn't test it | no | `Methods` |
| [`Propitech/FileOutsideAllowList`](#propitechfileoutsideallowlist) | a new file in a frozen folder | no | `Include` |
| [`Propitech/AuditTagOnExampleGroup`](#propitechaudittagonexamplegroup) | an audit tag on a whole group | no | `Tags` |
| [`Propitech/StyleReadInSystemSpec`](#propitechstylereadinsystemspec) | reading a style or a size in a system spec | no | |
| [`Propitech/UnwaitedAllReadInSystemSpec`](#propitechunwaitedallreadinsystemspec) | reading a list before all of it is on the page | no | |
| [`Propitech/FixedWaitInLockRaceSpec`](#propitechfixedwaitinlockracespec) | waiting a fixed time in a lock-race spec | no | |
| [`Propitech/SessionAtClockRelativeTime`](#propitechsessionatclockrelativetime) | a session that can fall on a day the school is closed | no | |
| [`Propitech/FixedDateWithoutFrozenClock`](#propitechfixeddatewithoutfrozenclock) | a fixed date in a spec that runs on the real clock | no | |

A cop with an entry under "Set first" reports nothing until you've set that up.

`Propitech/SeedUsesFactory` and `Propitech/SeedUsesContainer` are in the
[`business_logic`](https://github.com/propitech/business_logic) gem. Add
`business_logic` to `plugins` to use them.

### `Propitech/NoViewAssembly`

A view shows what the controller, a helper or a component gives it. In
`app/views`, the cop refuses:

- `.new` on a class, unless its name ends in `Component` or `Form`
- a query: `where`, `order`, `pluck`, `find_by`, `find_each`, `includes`,
  `joins`, `distinct` or `group`
- a lambda or proc kept in a local variable. You can still pass one straight to
  a call, such as simple_form's `label_method`.

```erb
<%# bad %>
<% label = SpaceLabel.new(space).to_s %>
<% rows = Taxon.kind_amenity.order(:name).to_a %>
<% step = ->(on:) { some_path(on:) } %>

<%# good %>
<%= space_label(space) %>
<%= render Card::Component.new(row: row) %>
<%= link_to t(".prev"), some_path(on: @cursor) %>
```

### `Propitech/EventStoreClientAccess`

Code publishes events through `DomainEvents::Publisher`, or a publisher built on
it. Outside the app's `DomainEvents` wrapper, the cop refuses any
`RubyEventStore` or `RailsEventStore` constant, and `event_store` on
`Rails.configuration` or `Rails.application.config`.

```ruby
# bad
Rails.configuration.event_store.publish(event)
raise RubyEventStore::EventNotFound
mount RailsEventStore::Browser, at: "/event_store"

# good
EventPublisher.new(actor: user).publish(DomainEvents::Booking::Booked, data: {booking_id: 1})
DomainEvents.find(event_id)
```

Routes are checked too, so mount the store's browser from inside the wrapper.

These files count as the wrapper. If yours is elsewhere, put its files in
`Exclude`:

```yaml
Propitech/EventStoreClientAccess:
  Exclude:
    - 'app/business_logic/domain_events.rb'
    - 'app/business_logic/domain_events/**/*'
    - 'config/initializers/domain_events.rb'
    - 'spec/support/domain_events.rb'
```

If your app uses other names, set `Namespaces`, `ClientAccessors` and
`Publisher`.

### `Propitech/EventName`

An event class sits at `DomainEvents::<Domain>::<Fact>`, and the fact is in the
past tense.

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

The last word has to end in `-ed` or be in `PastParticiples`, such as `paid` or
`sent`. A prefix from `ParticiplePrefixes` may come before it, as in `overpaid`.
If the cop refuses a correct irregular verb, add it to `PastParticiples`. If it
accepts a word that isn't in the past tense, such as `embed`, add that to
`NotPastTense`. Keep these lists the same as those of your app's event
generator.

If your events are elsewhere, set `Namespace` to the module and `BaseClass` to
the short name of the base class. The defaults are `DomainEvents` and `Event`.

### `Propitech/SubscriberShape`

A subscriber belongs to the domain that reacts to the event. A class that
inherits `DomainEvents::AsyncSubscriber` or `DomainEvents::SyncSubscriber` has
to:

- be named `<Domain>::<Reaction>Subscriber`, in
  `app/subscribers/<domain>/<reaction>_subscriber.rb`, at the root or in a pack
- call only its own domain's commands, `Commands::<Domain>::...`
- publish no event

A class named `...Subscriber` in `app/subscribers` has to inherit one of the two
directly.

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

When another domain has to react as well, give it its own subscriber to the same
event. Work that needs a second event is a saga, planned in its own ticket.

If your app uses other names, set `BaseClass` (one full name or a list),
`Directory`, `NameSuffix`, `CommandsNamespace`, `EventNamespace`, `Publisher`
and `PublishMethods`.

### `Propitech/CommentBudget`

A comment may have one line right above a class or module
(`MaxClassProseLines`), and two anywhere else (`MaxProseLines`). A line may have
100 characters (`MaxCommentLineLength`).

YARD tags such as `@param` may follow those lines, as many as you need. Indent
the text that continues a tag. A comment made only of directives, such as
`# frozen_string_literal: true` or `# rubocop:disable`, has no limit.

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

Turn it on once you've shortened the comments the app already has.

### `Propitech/FormSignInOutsideAllowList`

Signing in through the form is slow, so only the specs that test it should do
it. Name your form helper in `Methods` and those specs in `AllowedPaths`:

```yaml
Propitech/FormSignInOutsideAllowList:
  Enabled: true
  Methods:
    - sign_in_through_form
  AllowedPaths:
    - 'spec/system/users/**/*'
    - 'spec/system/claim_account_spec.rb'
```

Everywhere else, use your app's fast sign-in helper.

```ruby
# bad, in spec/system/schools/members_invite_teacher_spec.rb
before { sign_in_through_form(admin) }

# good, in spec/system/users/sessions_spec.rb
before { sign_in_through_form(user) }
```

### `Propitech/FileOutsideAllowList`

This cop stops people from adding files to a folder. Name the folder in
`Include` and the files it already has in `AllowedFiles`:

```yaml
Propitech/FileOutsideAllowList:
  Enabled: true
  Include:
    - 'spec/system/components/**/*_spec.rb'
  AllowedFiles:
    - 'spec/system/components/old_card_spec.rb'
```

To keep a new file, add it to `AllowedFiles` with the reason in a comment, or
write the reason in the file. The three comments have to be on these lines:

```ruby
# rubocop:disable Propitech/FileOutsideAllowList -- tests the drag handle in a real browser
# frozen_string_literal: true

RSpec.describe "New card", type: :system do
end
# rubocop:enable Propitech/FileOutsideAllowList
```

### `Propitech/AuditTagOnExampleGroup`

A tag on a `describe`, `context` or `feature` audits every example in it, so put
the tag on the one example you want audited. Name your tags in `Tags`:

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

Check styles and sizes in a component or view spec, which is faster. In
`spec/system`, the cop refuses `getComputedStyle` and `getBoundingClientRect` in
a script, and `native.size` and `native.location` on an element.

```ruby
# bad
page.evaluate_script("getComputedStyle(el).display")

# good, because a button has to be big enough to tap
# rubocop:disable Propitech/StyleReadInSystemSpec -- 44 px hit target
page.evaluate_script("document.querySelector('button').getBoundingClientRect().height")
# rubocop:enable Propitech/StyleReadInSystemSpec
```

Only an accessibility requirement, such as a hit target or a focus ring, is a
reason to disable it. Write that reason in the comment, because the cop doesn't
check that there is one.

Write the script in the spec itself, or in a method or `let` of the same file.
The cop can't see one that comes from another file or a constant.

### `Propitech/UnwaitedAllReadInSystemSpec`

`all` and `find_all` return as soon as one element is on the page. In
`spec/system`, the cop refuses to read their result straight away with `map`,
`pluck`, `count`, `size` or `length`. Give the number you expect, so that
Capybara waits for all of them.

```ruby
# bad
page.all("[role=menuitem]").map(&:text)
page.all("li", minimum: 1).size

# good
page.all("[role=menuitem]", count: 2).map(&:text)
expect(page).to have_css("li", count: 3)
```

If you don't know the exact number, `minimum:` or `between:` works too, from 2
up. `maximum:` alone doesn't, and neither does a matcher on an earlier line.

### `Propitech/FixedWaitInLockRaceSpec`

A slow machine can take longer than any number you choose. In a `describe` or
`context` tagged `:lock_race`, the cop refuses `join` with a number and `pop`
with a number for `timeout:`.

```ruby
# bad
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

The gem doesn't have these helpers, so your app has to define `LockRaces` first,
as movely does in `spec/support/lock_races.rb`.

### `Propitech/SessionAtClockRelativeTime`

A session can't fall on a day the school is closed. The school is closed on
Sunday, so a spec that builds a session at `1.day.ago` fails every Monday. The
cop refuses a `starts_at:` or `ends_at:` taken from the clock when a factory
named in `Factories` builds the session. The default is `occurrence`.

```ruby
# bad
create(:occurrence, starts_at: 2.hours.from_now)
create(:occurrence, starts_at: Date.yesterday.noon)
it "lists them", :open_day do
  create(:occurrence, starts_at: 2.days.from_now)
end

# good
create(:occurrence, starts_at: open_days_from_now(2))
it "lists today's sessions", :open_day do
  create(:occurrence, starts_at: 2.hours.from_now)
end
```

Your app has to define the `open_day` helpers and the hook behind the
`:open_day` tag first. Movely has them in `spec/support/open_days.rb` and
`spec/support/time_traveler.rb`.

### `Propitech/FixedDateWithoutFrozenClock`

A spec with a fixed date passes until that date, then fails on every pull
request. The cop refuses a date or time written out in an example or group,
unless the clock is frozen at a fixed time there.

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
```

Your app has to define the hook behind `freeze_time:` first, as movely does in
`spec/support/time_traveler.rb`. Without it, the tag silences the cop and the
clock keeps running.

If a `travel_to` block gets its date from a `let`, a variable or a helper, the
cop still reports the date. Freeze the whole group instead.

If the date is never compared with now, give the reason in a `real_clock` tag:

```ruby
it "prints the date", real_clock: "formatting only, never compared with now" do
  expect(format_date(Date.new(2026, 11, 3))).to eq("3 Nov 2026")
end
```

Use this tag, not a disable comment or an `Exclude`, and name the ticket in the
reason when the group is still to be fixed. A tag on a group covers its own
`let`, hooks and helper methods, but not the examples and groups inside it.

If your app uses other names, set `FreezingMetadata` for the `freeze_time` tag
and `RealClockMetadata` for `real_clock`. If a shared context freezes the clock,
add its name to `FreezingSharedContexts`.

## Development

```bash
bundle install
bundle exec rake   # RuboCop and RSpec
```

## License

[MIT](LICENSE.txt)
