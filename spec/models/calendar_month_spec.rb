require "rails_helper"

RSpec.describe CalendarMonth do
  let(:today) { Date.new(2026, 12, 6) }

  it "runs from the first to the last day of the month" do
    month = described_class.containing(Date.new(2027, 2, 14))

    expect(month.range).to eq(Date.new(2027, 2, 1)..Date.new(2027, 2, 28))
    expect(month.to_param).to eq("2027-02")
    expect(month.label).to eq("février 2027")
  end

  it "steps to the months before and after, across a year" do
    december = described_class.containing(today)

    expect(december.next.starts_on).to eq(Date.new(2027, 1, 1))
    expect(december.next.previous).to eq(december)
  end

  describe ".from_param" do
    it "reads « 2026-03 »" do
      expect(described_class.from_param("2026-03", today: today).starts_on).to eq(Date.new(2026, 3, 1))
    end

    it "gives the current month for bad or missing input" do
      [ nil, "", "2026-13", "mars", "2026-3" ].each do |value|
        expect(described_class.from_param(value, today: today)).to eq(described_class.current(today: today)), value.inspect
      end
    end

    it "allows next month, and brings anything later back to it" do
      expect(described_class.from_param("2027-01", today: today).starts_on).to eq(Date.new(2027, 1, 1))
      expect(described_class.from_param("2027-02", today: today)).to eq(described_class.latest(today: today))
      expect(described_class.from_param("2030-06", today: today).starts_on).to eq(Date.new(2027, 1, 1))
    end
  end
end
