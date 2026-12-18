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

  describe "#timesheet_cell_label" do
    it "names an entered cell by its column and day" do
      expect(helper.timesheet_cell_label(:dossiers, Date.new(2026, 12, 21))).to eq("Dossiers, lun. 21/12")
      expect(helper.timesheet_cell_label("ceg", nil)).to eq("CEG")
      expect(helper.timesheet_cell_label("prive_present", nil)).to eq("Heures")
    end
  end

  it "gives an entered cell and a day's total their stream ids" do
    expect(helper.timesheet_cell_id(Date.new(2026, 12, 21), :admin)).to eq("ts-cell-2026-12-21-admin")
    expect(helper.timesheet_day_total_id(Date.new(2026, 12, 21))).to eq("ts-total-2026-12-21")
  end

  it "reads a day as its French short name and dd/mm" do
    expect(helper.timesheet_weekday(Date.new(2026, 12, 20))).to eq("dim.")
    expect(helper.timesheet_short_date(Date.new(2026, 12, 20))).to eq("20/12")
  end

  it "covers every column in the header and every pay category in the top bar" do
    expect(described_class::TIMESHEET_GROUPS.flat_map { |_, columns| columns.map(&:first) }).to eq(Timesheet::COLUMNS)
    expect(described_class::TIMESHEET_CATEGORY_LABELS.keys).to eq(Timesheet::PAY_CATEGORIES.keys)
  end

  describe "#timesheet_item_category" do
    let(:session) { build(:session) }

    it "names the séance's pay category" do
      session.fliip_service.service_definition.pay_category = :semi_prive

      expect(helper.timesheet_item_category(session, show_to_define: false)).to eq("Semi-privé")
    end

    it "reads a missing category as Privé, or « À définir » for those who can set it" do
      session.fliip_service.service_definition.pay_category = nil

      expect(helper.timesheet_item_category(session, show_to_define: false)).to eq("Privé")
      expect(helper.timesheet_item_category(session, show_to_define: true)).to eq("À définir")
    end
  end

  describe "#timesheet_notes_cell_id" do
    it "names a day's Notes cell by its date" do
      expect(helper.timesheet_notes_cell_id(Date.new(2027, 1, 5))).to eq("notes-2027-01-05")
    end
  end
end
