require "rails_helper"

RSpec.describe TimesheetsHelper, type: :helper do
  def text(html)
    Nokogiri::HTML.fragment(html.to_s).text.squish
  end

  describe "#timesheet_deadline_note" do
    it "names the Sunday after the period, across a year change" do
      timesheet = Timesheet.new(starts_on: Date.new(2026, 12, 20))

      expect(helper.timesheet_deadline_note(timesheet))
        .to eq("Vous avez jusqu'au dimanche 3 janvier à minuit pour entrer vos heures et vos notes.")
    end
  end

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

    it "reads in the journal as the cell's hours, before and after, with the reason" do
      expect(helper.timesheet_log_tag(change)).to eq([ "Après transmission", "warning" ])
      expect(helper.timesheet_log_about(change)).to eq("lun. 21/12")
      expect(text(helper.timesheet_log_what(change))).to eq("Semi-privé, Absent 1 h → 0,5 h")
      expect(text(helper.timesheet_log_why(change))).to eq("Raison Faute de frappe")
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

    it "reads each kind in the journal: the column and signed hours, the day worked, and the note or reason" do
      added = logged("correction_added")
      expect(helper.timesheet_log_tag(added)).to eq([ "Ajustement", "adjust" ])
      expect(helper.timesheet_log_about(added)).to eq("pour le jeu. 10/12/2026")
      expect(text(helper.timesheet_log_what(added))).to eq("CEG +1,5 h")
      expect(helper.timesheet_log_why(added)).to eq("Cours oublié")

      removed = Nokogiri::HTML.fragment(helper.timesheet_log_what(logged("correction_removed", before: "-0.25", after: nil)))
      expect(removed.at_css("del.ts-log__hours").text).to eq("-0,25 h")
      expect(removed.text.squish).to eq("CEG -0,25 h supprimé")

      transmitted = logged("transmitted_correction_added", reason: "Oubli")
      expect(helper.timesheet_log_tag(transmitted)).to eq([ "Après transmission", "warning" ])
      expect(text(helper.timesheet_log_why(transmitted))).to eq("Raison Oubli")
    end

    it "says what a change after transmission did, for the message at the top" do
      expect(helper.timesheet_transmitted_change_what(logged("transmitted_correction_removed", before: "1.5", after: nil)))
        .to eq("Ajustement supprimé : CEG, +1,5 pour le jeu. 10/12/2026")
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

  describe "#timesheet_total_cards" do
    let(:timesheet) do
      corrections = Timesheet::Hours.new(ceg: 1.5)
      week1 = Timesheet::Hours.new(ceg: 2.0, prive_present: 1.0)
      week2 = Timesheet::Hours.new(semi_present: 0.5)
      instance_double(Timesheet, payroll_weeks: [ week1 + corrections, week2 ], corrections_hours: corrections,
                                 hours: week1 + week2 + corrections)
    end

    it "gives each pay category, then the total, its period and its weeks as payroll enters them" do
      cards = helper.timesheet_total_cards(timesheet, show_corrections: true)

      expect(cards.map(&:label)).to eq([ "Admin", "CEG", "Comptoir", "Ent. privé", "Semi-privé", "Serv. spéciaux", "Total" ])
      expect(cards.map { |card| [ card.hours, *card.weeks ] }.values_at(1, 3, 4, 6))
        .to eq([ [ 3.5, 3.5, 0.0 ], [ 1.0, 1.0, 0.0 ], [ 0.5, 0.0, 0.5 ], [ 5.0, 4.5, 0.5 ] ])
      expect(cards.map(&:corrections).values_at(1, 6)).to eq([ 1.5, 1.5 ])
      expect(cards.map(&:empty?).values_at(0, 1)).to eq([ true, false ])
      expect(cards.last).to be_total
    end

    it "counts no ajustements in week 1 for those who don't see them" do
      cards = helper.timesheet_total_cards(timesheet, show_corrections: false)

      expect(cards.map(&:corrections).uniq).to eq([ 0.0 ])
      expect(cards[1].weeks).to eq([ 3.5, 0.0 ])
    end

    it "says how much of week 1 is ajustements" do
      expect(helper.timesheet_corrections_share(1.5)).to eq("(dont +1,5 ajust.)")
      expect(helper.timesheet_corrections_share(-0.25)).to eq("(dont -0,25 ajust.)")
    end
  end

  describe "#timesheet_payroll_cell" do
    before do
      policy = instance_double(TimesheetPolicy, show_hhmm?: false)
      helper.define_singleton_method(:policy) { |_record| policy }
    end

    it "shows the hours, blank for 0" do
      expect(helper.timesheet_payroll_cell(2.5)).to eq("2,5")
      expect(helper.timesheet_payroll_cell(0.0)).to eq("")
    end

    it "marks hours that include ajustements with « ± », its title saying how much" do
      cell = Nokogiri::HTML.fragment(helper.timesheet_payroll_cell(3.5, 1.5))

      expect(cell.xpath("text()").text).to eq("3,5")
      expect(cell.at_css(".timesheet-period__adj")["title"]).to eq("dont +1,5 ajust.")
      expect(cell.at_css(".visually-hidden").text).to eq(" (dont +1,5 ajust.)")
      expect(text(helper.timesheet_payroll_cell(0.0, -1.0))).to start_with("0±")
    end
  end

  describe "the day panel" do
    it "reads a day's mix of pay categories, short, skipping those at 0" do
      hours = Timesheet::Hours.new(prive_present: 1.5, dossiers: 0.5, semi_absent: 1.0, admin: 0.25)

      expect(helper.timesheet_day_mix(hours)).to eq("Admin 0,25 · Privé 2 · Semi 1")
      expect(helper.timesheet_day_mix(Timesheet::Hours.new)).to eq("")
    end

    it "titles a day in full and names its stream targets" do
      expect(helper.timesheet_day_title(Date.new(2027, 1, 5))).to eq("Mardi 5 janvier")
      expect(helper.timesheet_marks_id(Date.new(2027, 1, 5))).to eq("ts-marks-2027-01-05")
      expect(helper.timesheet_day_summary_id(Date.new(2027, 1, 5))).to eq("ts-day-summary-2027-01-05")
    end
  end

  describe "the journal" do
    let(:timesheet) { build(:timesheet) }

    def entry(kind, **attrs)
      build(:timesheet_log_entry, timesheet: timesheet, kind: kind, day: Date.new(2026, 12, 22), **attrs)
    end

    it "groups entries by the day they were made: today, yesterday, then the date" do
      today = Date.new(2027, 1, 6)
      entries = [ Time.zone.local(2027, 1, 6, 9), Time.zone.local(2027, 1, 5, 18), Time.zone.local(2027, 1, 2, 8),
                  Time.zone.local(2026, 12, 31, 8), Time.zone.local(2026, 12, 31, 7) ].map { |at| entry("hours", created_at: at) }

      days = helper.timesheet_log_days(entries, today: today)

      expect(days.map(&:first)).to eq([ "Aujourd'hui", "Hier", "Samedi 2 janvier", "Jeudi 31 décembre 2026" ])
      expect(days.last.last.size).to eq(2)
    end

    it "reads a change to entered hours as the column, the old hours struck, then the new" do
      what = Nokogiri::HTML.fragment(helper.timesheet_log_what(entry("hours", column: "admin", before: "0.0", after: "2.0")))

      expect(what.text.squish).to eq("Admin 0 h → 2 h")
      expect(what.at_css("del").text).to eq("0 h")
      expect(what.at_css("strong").text).to eq("2 h")
      expect(helper.timesheet_log_tag(entry("hours"))).to eq([ "Heures", "hours" ])
      expect(helper.timesheet_log_about(entry("hours"))).to eq("mar. 22/12")
      expect(helper.timesheet_log_why(entry("hours"))).to be_nil
    end

    it "reads notes as what happened, with the text as the why, the old text struck" do
      added = entry("note_added", before: nil, after: "Formation")
      edited = entry("note_edited", before: "Formation", after: "Formation CEG")
      deleted = entry("note_deleted", before: "Formation", after: nil)

      expect([ added, edited, deleted ].map { |e| helper.timesheet_log_what(e) }).to eq([ "Note ajoutée", "Note modifiée", "Note supprimée" ])
      expect(helper.timesheet_log_why(added)).to eq("Formation")
      expect(Nokogiri::HTML.fragment(helper.timesheet_log_why(edited)).at_css("del").text).to eq("Formation")
      expect(text(helper.timesheet_log_why(edited))).to eq("FormationFormation CEG")
      expect(Nokogiri::HTML.fragment(helper.timesheet_log_why(deleted)).at_css("del").text).to eq("Formation")
      expect(helper.timesheet_log_tag(added)).to eq([ "Note", "note" ])
    end

    it "reads an automatic correction made, changed or dropped, with its note" do
      made = entry("automatic_correction_changed", author: nil, column: "prive_present", before: "0.0", after: "1.0", reason: "Séance tardive")
      changed = entry("automatic_correction_changed", author: nil, column: "prive_present", before: "1.0", after: "0.5")
      dropped = Nokogiri::HTML.fragment(helper.timesheet_log_what(entry("automatic_correction_changed", column: "prive_present", before: "-0.5", after: "0.0")))

      expect(helper.timesheet_log_tag(made)).to eq([ "Ajustement auto.", "adjust" ])
      expect(helper.timesheet_log_about(made)).to eq("pour le mar. 22/12/2026")
      expect(text(helper.timesheet_log_what(made))).to eq("Ent. privé, Présent +1 h")
      expect(text(helper.timesheet_log_what(changed))).to eq("Ent. privé, Présent +1 h → +0,5 h")
      expect(dropped.at_css("del").text).to eq("-0,5 h")
      expect(dropped.text.squish).to eq("Ent. privé, Présent -0,5 h retiré")
      expect(helper.timesheet_log_why(made)).to eq("Séance tardive")
      expect(helper.timesheet_log_author(made)).to eq("Automatique")
    end

    it "reads a status change as two badges, by « Automatique » without an author" do
      status = entry("status", day: nil, column: nil, before: "fermee", after: "verifiee", author: nil)

      badges = Nokogiri::HTML.fragment(helper.timesheet_log_what(status)).css(".badge")
      expect(badges.map(&:text)).to eq(%w[Fermée Vérifiée])
      expect(badges.map { |badge| badge["class"] }).to eq([ "badge badge--warning", "badge badge--chargee" ])
      expect(helper.timesheet_log_about(status)).to be_nil
      expect(helper.timesheet_log_author(status)).to eq("Automatique")
    end
  end

  describe "#timesheet_page_path" do
    it "opens a panel with `jour`" do
      owner = build_stubbed(:user)
      helper.define_singleton_method(:current_user) { owner }
      timesheet = build(:timesheet, user: owner)

      expect(helper.timesheet_page_path(timesheet, jour: "2026-12-22")).to eq(timesheet_path(periode: "2026-12-20", jour: "2026-12-22"))
      expect(helper.timesheet_page_path(timesheet)).to eq(timesheet_path(periode: "2026-12-20"))
    end
  end
end
