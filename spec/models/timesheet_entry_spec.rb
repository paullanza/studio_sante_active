require "rails_helper"

RSpec.describe TimesheetEntry do
  # The rules (days, columns, values) are specced through Timesheet#enter_hours
  # in spec/models/timesheet_spec.rb; this covers the entry on its own.
  before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

  it "reads a comma as a decimal point" do
    entry = build(:timesheet_entry, hours: " 1,25 ")

    expect(entry).to be_valid
    expect(entry.hours).to eq(BigDecimal("1.25"))
  end

  it "takes a value with no leading digit" do
    expect(build(:timesheet_entry, hours: ",5").hours).to eq(BigDecimal("0.5"))
  end

  it "keeps one row per day and column" do
    entry = create(:timesheet_entry)

    expect(build(:timesheet_entry, timesheet: entry.timesheet, worked_on: entry.worked_on)).not_to be_valid
    expect(build(:timesheet_entry, timesheet: entry.timesheet, worked_on: entry.worked_on, column: "ceg")).to be_valid
  end

  it "refuses a day after today, except on a Transmise timesheet, whose period has always ended" do
    open_one = create(:timesheet)
    transmitted = create(:timesheet, status: :transmise)

    expect(build(:timesheet_entry, timesheet: open_one, worked_on: Date.new(2026, 12, 30))).not_to be_valid
    expect(build(:timesheet_entry, timesheet: transmitted, worked_on: Date.new(2026, 12, 30))).to be_valid
  end

  describe ".hours_error" do
    it "says what is wrong with hours as typed, or nothing" do
      expect(described_class.hours_error("1,25")).to be_nil
      expect(described_class.hours_error("1.333")).to include("deux décimales")
      expect(described_class.hours_error("-1")).to include("deux décimales")
      expect(described_class.hours_error("25")).to eq("ne peut pas dépasser 24 h par jour")
      expect(described_class.hours_error(-1)).to eq("ne peut pas être négatif")
    end
  end
end
