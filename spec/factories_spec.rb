require "rails_helper"

RSpec.describe "Factories" do
  # In the first kept pay period (20 Dec 2026 – 2 Jan 2027), so records tied
  # to a day that has happened, like entered hours, are valid on any date.
  before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

  it "are all valid" do
    FactoryBot.lint traits: true
  end
end
