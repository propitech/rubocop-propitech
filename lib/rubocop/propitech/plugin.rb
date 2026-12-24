# frozen_string_literal: true

require "pathname"
require "lint_roller"

require_relative "version"
require_relative "../cop/propitech/audit_tag_on_example_group"
require_relative "../cop/propitech/comment_budget"
require_relative "../cop/propitech/event_name"
require_relative "../cop/propitech/event_store_client_access"
require_relative "../cop/propitech/file_outside_allow_list"
require_relative "../cop/propitech/fixed_date_without_frozen_clock"
require_relative "../cop/propitech/fixed_wait_in_lock_race_spec"
require_relative "../cop/propitech/form_sign_in_outside_allow_list"
require_relative "../cop/propitech/no_view_assembly"
require_relative "../cop/propitech/session_at_clock_relative_time"
require_relative "../cop/propitech/style_read_in_system_spec"
require_relative "../cop/propitech/subscriber_shape"
require_relative "../cop/propitech/unwaited_all_read_in_system_spec"

module RuboCop
  module Propitech
    # LintRoller plugin registering Propitech's cross-cutting Rails cops.
    class Plugin < LintRoller::Plugin
      def about
        @about ||= LintRoller::About.new(
          name: "rubocop-propitech",
          version: VERSION,
          homepage: "https://github.com/propitech/rubocop-propitech",
          description: "Cross-cutting RuboCop cops for Propitech Rails apps."
        )
      end

      def supported?(context)
        context.engine == :rubocop
      end

      def rules(_context)
        LintRoller::Rules.new(
          type: :path,
          config_format: :rubocop,
          value: Pathname.new(__dir__).join("../../../config/default.yml")
        )
      end
    end
  end
end
