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
    it "reads decimal hours as hours and minutes, to the nearest minute" do
      expect(helper.timesheet_hhmm(1.1)).to eq("1h06")
      expect(helper.timesheet_hhmm(0.25)).to eq("0h15")
      expect(helper.timesheet_hhmm(2.0)).to eq("2h00")
      expect(helper.timesheet_hhmm(0.33)).to eq("0h20")
      expect(helper.timesheet_hhmm(0.999)).to eq("1h00")
      expect(helper.timesheet_hhmm(12.75)).to eq("12h45")
      expect(helper.timesheet_hhmm(0)).to eq("0h00")
      expect(helper.timesheet_hhmm(-1.5)).to eq("-1h30")
    end
  end

  describe "#timesheet_hours with the hh:mm line" do
    # Pundit's `policy` is a controller helper method, not on the helper spec's view.
    def shown(shown)
      policy = instance_double(TimesheetPolicy, show_hhmm?: shown)
      helper.define_singleton_method(:policy) { |_record| policy }
    end

    it "puts the hh:mm under the decimal hours for those who see it" do
      shown(true)

      html = Nokogiri::HTML.fragment(helper.timesheet_hours(1.1))
      expect(html.children.first.text).to eq("1,1")
      expect(html.at_css("span.ts-hhmm").text).to eq("1h06")
      expect(helper.timesheet_decimal_hours(1.1)).to eq("1,1")
    end

    it "leaves zero alone" do
      shown(true)

      expect(helper.timesheet_hours(0.0)).to eq("0")
      expect(helper.timesheet_hours(0.0, blank_zero: true)).to eq("")
    end

    it "gives zero its « 0h00 » where every figure keeps one shape (the top bar's tiles)" do
      shown(true)

      expect(Nokogiri::HTML.fragment(helper.timesheet_hours(0.0, zero_hhmm: true)).at_css("span.ts-hhmm").text).to eq("0h00")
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
      expect(helper.timesheet_cell_label("prive_present", nil)).to eq("Ent. privé, Présent")
      expect(helper.timesheet_cell_label("total", nil)).to eq("Heures")
    end
  end

  describe "a super admin's change to a Transmise timesheet" do
    let(:change) do
      build(:timesheet_log_entry, kind: "transmitted_change", day: Date.new(2026, 12, 21), column: "semi_absent",
                                  before: "1.0", after: "0.5", reason: "Faute de frappe")
    end

    it "reads as one line in the log" do
      expect(helper.timesheet_log_change(change))
        .to eq("Modifiée après transmission, Semi-privé, Absent, lun. 21/12 : 1 → 0,5 · Raison : « Faute de frappe »")
    end

    it "offers the period's 14 days and every column" do
      timesheet = build(:timesheet)

      expect(helper.timesheet_change_day_choices(timesheet).first).to eq([ "dim. 20/12/2026", "2026-12-20" ])
      expect(helper.timesheet_change_day_choices(timesheet).size).to eq(14)
      expect(helper.timesheet_change_column_choices.map(&:last)).to eq(Timesheet::COLUMNS.map(&:to_s))
    end
  end

  describe "hours corrections" do
    def logged(kind, **attrs)
      build(:timesheet_log_entry, kind: kind, day: Date.new(2026, 12, 10), column: "ceg", before: nil, after: "1.5",
                                  reason: "Cours oublié", **attrs)
    end

    it "reads each kind as one line in the log" do
      expect(helper.timesheet_log_change(logged("correction_added")))
        .to eq("Correction ajoutée : CEG, +1,5 pour le jeu. 10/12/2026 · « Cours oublié »")
      expect(helper.timesheet_log_change(logged("correction_removed", before: "-0.25", after: nil)))
        .to eq("Correction supprimée : CEG, -0,25 pour le jeu. 10/12/2026 · « Cours oublié »")
      expect(helper.timesheet_log_change(logged("transmitted_correction_added", reason: "Oubli")))
        .to eq("Modifiée après transmission, correction ajoutée : CEG, +1,5 pour le jeu. 10/12/2026 · Raison : « Oubli »")
    end

    it "says what a change after transmission did, for the message at the top" do
      expect(helper.timesheet_transmitted_change_what(logged("transmitted_correction_removed", before: "1.5", after: nil)))
        .to eq("Correction supprimée : CEG, +1,5 pour le jeu. 10/12/2026")
    end

    it "signs hours" do
      expect(helper.timesheet_signed_hours(BigDecimal("1.5"))).to eq("+1,5")
      expect(helper.timesheet_signed_hours("-0.25")).to eq("-0,25")
    end

    it "offers the columns the viewer may correct" do
      expect(helper.timesheet_correction_column_choices(Timesheet::ENTERED_COLUMNS))
        .to eq([ %w[Admin admin], %w[CEG ceg], %w[Comptoir comptoir], %w[Dossiers dossiers] ])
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
