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
end
