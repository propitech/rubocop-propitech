# frozen_string_literal: true

require "spec_helper"

RSpec.describe Gem::Specification do
  it "lets the gem be pushed to no gem server" do
    spec = described_class.load(File.expand_path("../rubocop-propitech.gemspec", __dir__))

    reason = "the gem is never published, and without this key or with a real server there " \
             "`gem push` sends it: keep the key and a .invalid host, which never resolves"

    expect(spec.metadata["allowed_push_host"]).to eq("https://never-published.invalid"), reason
  end
end
