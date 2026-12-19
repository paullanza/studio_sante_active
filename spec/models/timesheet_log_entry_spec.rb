require "rails_helper"

RSpec.describe TimesheetLogEntry do
  let(:timesheet) { create(:timesheet) }

  describe ".record!" do
    it "logs a change by someone other than the owner" do
      manager = create(:user, :manager)

      entry = described_class.record!(timesheet: timesheet, by: manager, kind: :hours, day: timesheet.starts_on,
                                      column: :ceg, before: "0.0", after: "2.0")

      expect(entry).to have_attributes(timesheet: timesheet, author: manager, kind: "hours", column: "ceg",
                                       before: "0.0", after: "2.0")
    end

    it "logs nothing for the owner, or with no one" do
      expect(described_class.record!(timesheet: timesheet, by: timesheet.user, kind: :note_added, after: "x")).to be_nil
      expect(described_class.record!(timesheet: timesheet, by: nil, kind: :note_added, after: "x")).to be_nil
      expect(described_class.count).to eq(0)
    end
  end

  describe ".record_status!" do
    it "logs every status change, the owner's and the app's (no author) included" do
      admin = create(:user, :admin)

      by_admin = described_class.record_status!(timesheet: timesheet, by: admin, from: "fermee", to: "verifiee")
      automatic = described_class.record_status!(timesheet: timesheet, by: nil, from: "ouverte", to: "fermee")

      expect(by_admin).to have_attributes(kind: "status", author: admin, before: "fermee", after: "verifiee")
      expect(automatic).to have_attributes(kind: "status", author: nil, before: "ouverte", after: "fermee")
    end

    it "refuses an unknown status" do
      expect(build(:timesheet_log_entry, :status, after: "payee")).not_to be_valid
      expect(build(:timesheet_log_entry, :status)).to be_valid
    end
  end

  it "refuses an unknown kind, and an hours change without an entered column" do
    expect(build(:timesheet_log_entry, kind: "autre")).not_to be_valid
    expect(build(:timesheet_log_entry, column: "prive_present")).not_to be_valid
    expect(build(:timesheet_log_entry, :note_added)).to be_valid
  end

  it "lists newest first" do
    older = create(:timesheet_log_entry, timesheet: timesheet, created_at: 2.hours.ago)
    newer = create(:timesheet_log_entry, timesheet: timesheet)

    expect(timesheet.log_entries.newest_first).to eq([ newer, older ])
  end
end
