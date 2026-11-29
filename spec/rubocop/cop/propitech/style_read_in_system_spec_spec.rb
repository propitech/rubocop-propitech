# frozen_string_literal: true

require "spec_helper"
require "rubocop/propitech/plugin"

RSpec.describe RuboCop::Cop::Propitech::StyleReadInSystemSpec, :config do
  let(:cop_config) { { "Include" => ["spec/system/**/*"] } }

  def script_message(read)
    format(described_class::MSG_SCRIPT, read: read)
  end

  def native_message(read)
    format(described_class::MSG_NATIVE, read: read)
  end

  it "flags a getComputedStyle read in evaluate_script" do
    expect_offense(<<~RUBY, "spec/system/components/schedule/grid_spec.rb")
      display = page.evaluate_script("getComputedStyle(document.querySelector('.grid')).display")
                                     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{script_message("getComputedStyle")}
    RUBY
  end

  it "flags a getBoundingClientRect read in execute_script and evaluate_async_script" do
    expect_offense(<<~RUBY, "spec/system/components/schedule/grid_spec.rb")
      page.execute_script("return el.getBoundingClientRect().width")
                          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
      page.evaluate_async_script("el.getBoundingClientRect()", 1)
                                 ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
    RUBY
  end

  it "flags a read inside an interpolated script" do
    expect_offense(<<~'RUBY', "spec/system/a_spec.rb")
      page.evaluate_script("getComputedStyle(#{selector}).color")
                           ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Do not read a computed style or a box (`getComputedStyle`) in a system spec: pin it in the component or view spec. A read for an accessibility requirement stays with a `rubocop:disable` comment that gives the reason.
    RUBY
  end

  it "flags a read in a heredoc with .squish, on the whole argument" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script(<<~JS.squish)
                           ^^^^^^^^^^^^ #{script_message("getComputedStyle")}
        getComputedStyle(document.querySelector('.grid')).display
      JS
    RUBY
  end

  it "flags a read in a heredoc with .strip, on the whole argument" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script(<<~JS.strip)
                           ^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
        document.querySelector('button').getBoundingClientRect().height
      JS
    RUBY
  end

  it "flags a read in a heredoc with chained trims, on the whole argument" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script(<<~JS.strip.squish)
                           ^^^^^^^^^^^^^^^^^^ #{script_message("getComputedStyle")}
        getComputedStyle(document.querySelector('.grid')).display
      JS
    RUBY
  end

  it "flags a read in a string with .squish and in one with .chomp, on the whole argument" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script("getComputedStyle(el).display  ".squish)
                           ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{script_message("getComputedStyle")}
      page.execute_script("el.getBoundingClientRect()\\n".chomp)
                          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
    RUBY
  end

  it "passes a heredoc script with .squish that reads no style" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script(<<~JS.squish)
        document.title
      JS
    RUBY
  end

  it "flags a read given to an endless-def helper that interpolates its argument", :ruby34 do
    expect_offense(<<~'RUBY', "spec/system/a_spec.rb")
      def measure(script) = page.evaluate_script("(() => { #{script} })()")

      measure("return document.querySelector('button').getBoundingClientRect().height")
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Do not read a computed style or a box (`getBoundingClientRect`) in a system spec: pin it in the component or view spec. A read for an accessibility requirement stays with a `rubocop:disable` comment that gives the reason.
    RUBY
  end

  it "flags a read given to a helper defined after the call, with a normal def and execute_script" do
    expect_offense(<<~'RUBY', "spec/system/a_spec.rb")
      run("getComputedStyle(el).display")
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Do not read a computed style or a box (`getComputedStyle`) in a system spec: pin it in the component or view spec. A read for an accessibility requirement stays with a `rubocop:disable` comment that gives the reason.

      def run(code)
        page.execute_script("return (function () { #{code} })()")
      end
    RUBY
  end

  it "flags a read given as a keyword argument to a helper", :ruby34 do
    expect_offense(<<~'RUBY', "spec/system/a_spec.rb")
      def kw(script:) = page.evaluate_script("(() => { #{script} })()")

      kw(script: "getComputedStyle(el).color")
                 ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Do not read a computed style or a box (`getComputedStyle`) in a system spec: pin it in the component or view spec. A read for an accessibility requirement stays with a `rubocop:disable` comment that gives the reason.
    RUBY
  end

  it "reads a helper with a destructured parameter without error and follows it" do
    expect_offense(<<~'RUBY', "spec/system/a_spec.rb")
      def size_of((width, height), script)
        page.evaluate_script("#{width} #{height} #{script}")
      end

      size_of([1, 2], "el.getBoundingClientRect()")
                      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Do not read a computed style or a box (`getBoundingClientRect`) in a system spec: pin it in the component or view spec. A read for an accessibility requirement stays with a `rubocop:disable` comment that gives the reason.
    RUBY
  end

  it "does not follow a constant defined in another file" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script(MemberCardProbe::LINK)
    RUBY
  end

  it "passes a helper call that reads no style", :ruby34 do
    expect_no_offenses(<<~'RUBY', "spec/system/a_spec.rb")
      def measure(script) = page.evaluate_script("(() => { #{script} })()")

      measure("return document.title")
    RUBY
  end

  it "passes a call to a method that does not interpolate its argument into a script", :ruby34 do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      def label(text) = page.evaluate_script("document.title")
      def other(text) = text.upcase

      label("getComputedStyle")
      other("getComputedStyle")
    RUBY
  end

  it "flags native.size and native.location" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      find("button").native.size
      ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{native_message("native.size")}
      find("button").native.location
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{native_message("native.location")}
    RUBY
  end

  it "flags a read inside a heredoc script" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script(<<~JS)
                           ^^^^^ Do not read a computed style or a box (`getBoundingClientRect`) in a system spec: pin it in the component or view spec. A read for an accessibility requirement stays with a `rubocop:disable` comment that gives the reason.
        const el = document.querySelector("button")
        return el.getBoundingClientRect().height
      JS
    RUBY
  end

  it "passes a heredoc script that reads no style" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script(<<~JS)
        return document.title
      JS
    RUBY
  end

  it "flags native.size through safe navigation" do
    expect_offense(<<~RUBY, "spec/system/a_spec.rb")
      find("button")&.native&.size
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{native_message("native.size")}
    RUBY
  end

  it "passes a script that reads no style" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      page.evaluate_script("document.title")
      page.execute_script("window.scrollTo(0, 0)")
      element.size
      element.native.text
    RUBY
  end

  it "passes a read outside the system-spec paths" do
    cop_config["Include"] = ["spec/system/**/*"]
    expect_no_offenses(<<~RUBY, "spec/components/grid_spec.rb")
      page.evaluate_script("getComputedStyle(el).display")
    RUBY
  end

  context "with a script a same-file def or let returns" do
    it "flags a bare call of an endless def that returns a heredoc, at the call site", :ruby34 do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script = <<~JS.squish
          document.querySelector('button').getBoundingClientRect().height
        JS

        page.evaluate_script(measure_script)
                             ^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
      RUBY
    end

    it "flags a bare call of a regular def that returns a heredoc" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script
          <<~JS
            getComputedStyle(document.body).display
          JS
        end

        page.execute_script(measure_script)
                            ^^^^^^^^^^^^^^ #{script_message("getComputedStyle")}
      RUBY
    end

    it "reads through chained trimmers on the method body and on the call" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script
          <<~JS.strip.squish
            el.getBoundingClientRect().width
          JS
        end

        page.evaluate_script(measure_script.chomp)
                             ^^^^^^^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
      RUBY
    end

    it "flags a method defined after the call" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        page.evaluate_script(measure_script)
                             ^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}

        def measure_script
          "el.getBoundingClientRect().height"
        end
      RUBY
    end

    it "reads a method with several statements by its last expression" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script
          note = "getComputedStyle is not read here"
          "el.getBoundingClientRect().height"
        end

        def other_script
          "el.getBoundingClientRect().height"
          "return 1"
        end

        page.evaluate_script(measure_script)
                             ^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
        page.evaluate_script(other_script)
      RUBY
    end

    it "flags a helper called inside an interpolated script, on the whole argument", :ruby34 do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script = <<~JS.squish
          (el) => el.getBoundingClientRect().height
        JS

        page.evaluate_script("(\#{measure_script})(\#{selector.to_json})")
                             ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
      RUBY
    end

    it "flags a regular def returning a heredoc, called inside an interpolated heredoc script" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script
          <<~JS
            getComputedStyle(el)
          JS
        end

        page.evaluate_script(<<~JS.squish)
                             ^^^^^^^^^^^^ #{script_message("getComputedStyle")}
          return (\#{measure_script})(el)
        JS
      RUBY
    end

    it "flags a helper interpolated into the second of two literals joined by a line continuation" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script
          "el.getBoundingClientRect().height"
        end

        page.evaluate_script("(" \\
                             ^^^^^ #{script_message("getBoundingClientRect")}
                             "\#{measure_script})()")
      RUBY
    end

    it "reads a def of a shared context of the same file that the group includes", :ruby34 do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        RSpec.shared_context "with a probe" do
          def measure_script = "el.getBoundingClientRect().height"
        end

        RSpec.describe "Measuring" do
          include_context "with a probe"

          it "measures" do
            page.evaluate_script(measure_script)
                                 ^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
          end
        end
      RUBY
    end

    it "reads the def of the nearest scope when two groups define the same method name", :ruby34 do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        RSpec.describe "First" do
          def measure_script = "document.title"

          it "reads the title" do
            page.evaluate_script(measure_script)
          end
        end

        RSpec.describe "Second" do
          def measure_script = "el.getBoundingClientRect().height"

          it "measures" do
            page.evaluate_script(measure_script)
                                 ^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
          end
        end
      RUBY
    end

    it "passes a def whose script reads no style, bare and interpolated", :ruby34 do
      expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
        def count_script = <<~JS.squish
          document.querySelectorAll('li').length
        JS

        def label_script
          "document.title"
        end

        page.evaluate_script(count_script)
        page.evaluate_script("(\#{label_script})(\#{selector.to_json})")
      RUBY
    end

    it "does not read a call with arguments or a call with a receiver" do
      expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
        def measure_script(name)
          "\#{name}.getBoundingClientRect().height"
        end

        def probe_script
          "el.getBoundingClientRect().height"
        end

        page.evaluate_script(measure_script("el"))
        page.evaluate_script(helpers.probe_script)
        page.evaluate_script("(\#{self.probe_script})()")
      RUBY
    end

    it "flags a let returning a heredoc, at the call site" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        let(:measure_script) do
          <<~JS.squish
            el.getBoundingClientRect().height
          JS
        end

        it "measures" do
          page.evaluate_script(measure_script)
                               ^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
        end
      RUBY
    end

    it "flags a let! with a brace block, called inside an interpolated script" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        let!(:measure_script) { "getComputedStyle(el).display" }

        it "measures" do
          page.execute_script("return \#{measure_script}")
                              ^^^^^^^^^^^^^^^^^^^^^^^^^^ #{script_message("getComputedStyle")}
        end
      RUBY
    end

    it "takes the let of the nearest scope, then any let of that name in the file" do
      expect_offense(<<~RUBY, "spec/system/a_spec.rb")
        describe "a" do
          let(:measure_script) { "return 1" }

          it("measures") { page.evaluate_script(measure_script) }
        end

        describe "b" do
          let(:measure_script) { "el.getBoundingClientRect()" }

          it("measures") { page.evaluate_script(measure_script) }
                                                ^^^^^^^^^^^^^^ #{script_message("getBoundingClientRect")}
        end

        shared_context "probe" do
          let(:probe_script) { "getComputedStyle(el)" }
        end

        describe "c" do
          include_context "probe"

          it("measures") { page.evaluate_script(probe_script) }
                                                ^^^^^^^^^^^^ #{script_message("getComputedStyle")}
        end
      RUBY
    end

    it "does not flag a let whose script has no style read" do
      expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
        let(:count_script) { "return document.querySelectorAll('li').length" }

        it "counts" do
          page.evaluate_script(count_script)
        end
      RUBY
    end

    it "does not read a let_it_be or a subject" do
      expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
        let_it_be(:measure_script) { "el.getBoundingClientRect().height" }
        subject(:probe_script) { "getComputedStyle(el)" }

        it "measures" do
          page.evaluate_script(measure_script)
          page.evaluate_script(probe_script)
        end
      RUBY
    end

    it "does not read a call of a let that has a receiver or arguments" do
      expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
        let(:measure_script) { "el.getBoundingClientRect().height" }

        it "measures" do
          page.evaluate_script(helpers.measure_script)
          page.evaluate_script(measure_script("el"))
        end
      RUBY
    end

    it "ends on a let that calls itself" do
      expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
        let(:loop_script) { "\#{loop_script}" }

        it("measures") { page.evaluate_script(loop_script) }
      RUBY
    end

    it "ends on a helper that calls itself" do
      expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
        def loop_script
          "\#{loop_script}"
        end

        page.evaluate_script(loop_script)
      RUBY
    end
  end

  it "is silenced by a rubocop:disable comment that carries the reason" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      # rubocop:disable Propitech/StyleReadInSystemSpec -- 44 px hit target (accessibility)
      height = page.evaluate_script("document.querySelector('button').getBoundingClientRect().height")
      # rubocop:enable Propitech/StyleReadInSystemSpec
    RUBY
  end

  it "is silenced by a trailing rubocop:disable comment" do
    expect_no_offenses(<<~RUBY, "spec/system/a_spec.rb")
      find("a").native.size # rubocop:disable Propitech/StyleReadInSystemSpec -- focus ring
    RUBY
  end

  it "ships disabled, at warning severity, scoped to the system specs" do
    default = YAML.load_file(File.expand_path("../../../../config/default.yml", __dir__))
    expect(default.fetch("Propitech/StyleReadInSystemSpec"))
      .to include("Enabled" => false, "Severity" => "warning", "Include" => ["spec/system/**/*"])
  end
end
