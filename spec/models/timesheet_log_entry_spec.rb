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

  describe "a super admin's change to a Transmise timesheet" do
    let(:super_admin) { create(:user, :super_admin) }

    def change(**attrs)
      build(:timesheet_log_entry, timesheet: timesheet, author: super_admin, kind: "transmitted_change",
                                  column: "prive_present", before: "1.0", after: "0.5", reason: "Faute de frappe", **attrs)
    end

    it "takes any column, entered or computed, with a reason" do
      expect(change).to be_valid
      expect(change(column: "admin")).to be_valid
      expect(change(column: "total")).not_to be_valid
    end

    it "needs a reason, a day in the period and an author" do
      expect(change(reason: " ")).not_to be_valid
      expect(change(reason: nil)).not_to be_valid
      expect(change(day: timesheet.starts_on - 1)).not_to be_valid
      expect(change(author: nil)).not_to be_valid
    end

    it "is listed among the timesheet's changes after transmission, not the other kinds" do
      create(:timesheet_log_entry, timesheet: timesheet)
      kept = change.tap(&:save!)

      expect(timesheet.transmitted_changes).to eq([ kept ])
    end
  end

  # Hours corrections (ENG-228).
  describe "a correction added or removed" do
    def logged(kind, **attrs)
      build(:timesheet_log_entry, timesheet: timesheet, kind: kind, day: timesheet.starts_on - 10, column: "prive_present",
                                  before: nil, after: "-1.0", reason: "Compté deux fois", **attrs)
    end

    it "keeps a day worked before the period and any column" do
      expect(logged("correction_added")).to be_valid
      expect(logged("correction_removed", column: "total")).not_to be_valid
      expect(logged("correction_added", day: nil)).not_to be_valid
    end

    it "needs an author and a reason after transmission, and is listed among those changes" do
      super_admin = create(:user, :super_admin)

      expect(logged("transmitted_correction_added", author: nil)).not_to be_valid
      expect(logged("transmitted_correction_added", author: super_admin, reason: " ")).not_to be_valid
      kept = logged("transmitted_correction_removed", author: super_admin).tap(&:save!)
      logged("correction_added").save!

      expect(timesheet.transmitted_changes).to eq([ kept ])
    end
  end
end
