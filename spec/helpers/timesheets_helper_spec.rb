require "rails_helper"

RSpec.describe TimesheetsHelper, type: :helper do
  describe "#timesheet_hours" do
    it "reads hours French style, without a trailing « ,0 »" do
      expect(helper.timesheet_hours(1.5)).to eq("1,5")
      expect(helper.timesheet_hours(2.0)).to eq("2")
      expect(helper.timesheet_hours(0.25)).to eq("0,25")
    end

    it "shows zero, or nothing for a day's empty cell" do
      expect(helper.timesheet_hours(0.0)).to eq("0")
      expect(helper.timesheet_hours(0.0, blank_zero: true)).to eq("")
    end
  end

  it "labels a day with its French short name" do
    expect(helper.timesheet_day_label(Date.new(2026, 12, 20))).to eq("dim. 20/12")
  end

  it "labels every column for the phone cards" do
    expect(described_class::TIMESHEET_COLUMN_LABELS.keys).to eq(Timesheet::COLUMNS)
    expect(described_class::TIMESHEET_COLUMN_LABELS[:prive_present]).to eq("Entraînement privé · Présent")
  end
end
