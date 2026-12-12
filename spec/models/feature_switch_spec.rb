require "rails_helper"

RSpec.describe FeatureSwitch do
  it "is off when there is no row" do
    expect(described_class.on?(:timesheet)).to be(false)
  end

  it "is off when the row has no enabled_at" do
    create(:feature_switch, name: "timesheet")

    expect(described_class.on?(:timesheet)).to be(false)
  end

  it "is on once turned on, and keeps its first enabled_at when turned on again" do
    travel_to Time.zone.local(2026, 12, 15, 9, 0) do
      described_class.turn_on!(:timesheet)
    end
    described_class.turn_on!("timesheet")

    expect(described_class.on?(:timesheet)).to be(true)
    expect(described_class.find_by!(name: "timesheet").enabled_at).to eq(Time.zone.local(2026, 12, 15, 9, 0))
  end

  it "is off again once turned off" do
    described_class.turn_on!(:timesheet)
    described_class.turn_off!(:timesheet)

    expect(described_class.on?(:timesheet)).to be(false)
  end

  it "refuses an unknown name and a duplicate" do
    create(:feature_switch, name: "timesheet")

    expect(build(:feature_switch, name: "inconnu")).not_to be_valid
    expect(build(:feature_switch, name: "timesheet")).not_to be_valid
  end
end
