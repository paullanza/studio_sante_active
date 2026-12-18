require "rails_helper"

RSpec.describe TimesheetsHelper, type: :helper do
  describe "#timesheet_hours" do
    before do
      policy = instance_double(TimesheetPolicy, show_hhmm?: false)
      helper.define_singleton_method(:policy) { |_record| policy }
    end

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

  describe "#timesheet_hhmm" do
    # « 1 h 06 » as the helper writes it, with narrow no-break spaces.
    def hhmm(text) = text.tr(" ", TimesheetsHelper::HHMM_SPACE)

    it "reads decimal hours as hours and minutes, to the nearest minute" do
      expect(helper.timesheet_hhmm(1.1)).to eq(hhmm("1 h 06"))
      expect(helper.timesheet_hhmm(0.25)).to eq(hhmm("0 h 15"))
      expect(helper.timesheet_hhmm(2.0)).to eq(hhmm("2 h 00"))
      expect(helper.timesheet_hhmm(0.33)).to eq(hhmm("0 h 20"))
      expect(helper.timesheet_hhmm(0.999)).to eq(hhmm("1 h 00"))
      expect(helper.timesheet_hhmm(12.75)).to eq(hhmm("12 h 45"))
      expect(helper.timesheet_hhmm(0)).to eq(hhmm("0 h 00"))
      expect(helper.timesheet_hhmm(-1.5)).to eq(hhmm("-1 h 30"))
    end
  end

  describe "#timesheet_hours with the hh:mm line" do
    # « 1 h 06 » as the helper writes it, with narrow no-break spaces.
    def hhmm(text) = text.tr(" ", TimesheetsHelper::HHMM_SPACE)

    # Pundit's `policy` is a controller helper method, not on the helper spec's view.
    def shown(shown)
      policy = instance_double(TimesheetPolicy, show_hhmm?: shown)
      helper.define_singleton_method(:policy) { |_record| policy }
    end

    it "puts the hh:mm under the decimal hours for those who see it" do
      shown(true)

      html = Nokogiri::HTML.fragment(helper.timesheet_hours(1.1))
      expect(html.children.first.text).to eq("1,1")
      expect(html.at_css("span.ts-hhmm").text).to eq(hhmm("1 h 06"))
      expect(helper.timesheet_decimal_hours(1.1)).to eq("1,1")
    end

    it "leaves zero alone" do
      shown(true)

      expect(helper.timesheet_hours(0.0)).to eq("0")
      expect(helper.timesheet_hours(0.0, blank_zero: true)).to eq("")
    end

    it "shows decimal hours alone to those who don't see it" do
      shown(false)

      expect(helper.timesheet_hours(1.1)).to eq("1,1")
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
