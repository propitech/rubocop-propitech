# frozen_string_literal: true

require "spec_helper"
require "rubocop/propitech/plugin"

RSpec.describe RuboCop::Cop::Propitech::UnwaitedAllReadInSystemSpec, :config do
  let(:cop_config) { { "Include" => ["spec/system/**/*"] } }

  def list_message(reader, query = "all")
    format(described_class::MSG_LIST, reader: reader, query: query)
  end

  def number_message(reader, query = "all")
    format(described_class::MSG_NUMBER, reader: reader, query: query)
  end

  it "asks for count: in the call for a map read" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.all("[role=menuitem]").map(&:text)
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^ `map` can read a partial list from `all`. Put the full expected number in the `all` call itself, as `count:`, even after an earlier matcher.
    RUBY
  end

  it "asks for have_css in place of a size read" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.all("li").size
      ^^^^^^^^^^^^^^ `size` can count a partial list from `all`. Use `have_css(selector, count: n)` instead of the read.
    RUBY
  end

  it "flags pluck, count and length, each with its message" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.all("li").pluck(:id).uniq
      ^^^^^^^^^^^^^^ #{list_message("pluck")}
      page.all("li").count
      ^^^^^^^^^^^^^^ #{number_message("count")}
      page.all("li").length
      ^^^^^^^^^^^^^^ #{number_message("length")}
    RUBY
  end

  it "flags find_all, another element, no receiver and safe navigation" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.find_all("li").size
      ^^^^^^^^^^^^^^^^^^^ #{number_message("size", "find_all")}
      menu.all("li").map(&:text)
      ^^^^^^^^^^^^^^ #{list_message("map")}
      all("li").size
      ^^^^^^^^^ #{number_message("size")}
      page&.all("li")&.map(&:text)
      ^^^^^^^^^^^^^^^ #{list_message("map")}
    RUBY
  end

  it "flags an :xpath selector, visible: :all and a selector held in a variable" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.all(:xpath, "//li").size
      ^^^^^^^^^^^^^^^^^^^^^^^^ #{number_message("size")}
      page.all("li", visible: :all).size
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{number_message("size")}
      page.all(selector).size
      ^^^^^^^^^^^^^^^^^^ #{number_message("size")}
    RUBY
  end

  it "flags a map with a block and a numbered parameter" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.all("li").map { |item| item.text }
      ^^^^^^^^^^^^^^ #{list_message("map")}
      page.all("li").map { _1.text }
      ^^^^^^^^^^^^^^ #{list_message("map")}
    RUBY
  end

  it "flags a map with an it block", :ruby34 do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.all("li").map { it.text }
      ^^^^^^^^^^^^^^ #{list_message("map")}
    RUBY
  end

  it "flags a call with a filter block" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.all("li") { |item| item.visible? }.map(&:text)
      ^^^^^^^^^^^^^^ #{list_message("map")}
      page.all("li", &:visible?).size
      ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{number_message("size")}
    RUBY
  end

  it "flags a chain broken across lines on the line of the call" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      texts = page.all("li")
              ^^^^^^^^^^^^^^ #{list_message("map")}
        .map(&:text)
    RUBY
  end

  it "flags a read that follows a matcher on the line before" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      expect(page).to have_css("li", count: 2)
      page.all("li").map(&:text)
      ^^^^^^^^^^^^^^ #{list_message("map")}
    RUBY
  end

  it "flags an options-only call with no waiting option" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      all(text: "x").size
      ^^^^^^^^^^^^^^ #{number_message("size")}
    RUBY
  end

  ["minimum: 0", "minimum: 1", "maximum: 3", "between: 0..3", "between: 1...3",
   "between: (1..3)", "between: ..3", "between: 1..", "wait: 5"].each do |option|
    it "flags a call with only #{option}" do
      expect(inspect_source(%(page.all("li", #{option}).size\n), "spec/system/a_spec.rb").size).to eq(1)
    end
  end

  ["count: 2", "count: 0", "count: expected", "minimum: 2", "minimum: expected", "between: 2..3",
   "between: 2..", "between: expected", "between: low..3", "minimum: 1, count: 2"].each do |option|
    it "passes a call with #{option}" do
      expect(inspect_source(%(page.all("li", #{option}).size\n), "spec/system/a_spec.rb")).to be_empty
    end
  end

  it "passes all with no argument and all with a matcher" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      Member.all.map(&:name)
      Member.all.pluck(:id)
      Member.all.count
      expect(sizes).to all(eq(1))
    RUBY
  end

  it "passes a call whose options it cannot read", :ruby34 do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      page.all("li", **options).size
      def rows(...) = page.all(...).size
    RUBY
  end

  it "passes a result held in a variable" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      links = page.all("a")
      links.map(&:text)
    RUBY
  end

  it "passes a result returned by a helper method", :ruby34 do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      def lanes = page.all(".lane")
      lanes.size
    RUBY
  end

  it "passes a reader outside the list" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      page.all("li").flat_map(&:text)
      page.all("li").last
      page.all("li").each(&:click)
    RUBY
  end

  it "passes a spec outside spec/system" do
    expect_no_offenses(<<~RUBY, "spec/components/a_spec.rb")
      page.all("li").size
    RUBY
  end

  it "ships disabled, scoped to the system specs" do
    default = YAML.load_file(File.expand_path("../../../../config/default.yml", __dir__))
    expect(default.fetch("Propitech/UnwaitedAllReadInSystemSpec"))
      .to include("Enabled" => false, "Include" => ["spec/system/**/*"])
  end
end
