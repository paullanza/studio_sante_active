require "rails_helper"

RSpec.describe "Feuille de temps", type: :request do
  before { travel_to Time.zone.local(2027, 1, 6, 12, 0) } # in the period of 3–16 Jan 2027

  let(:me) { create(:user) }

  def nav_links_to_timesheet?
    Nokogiri::HTML(response.body).css("nav.top-nav a[href='#{timesheet_path}']").any?
  end

  it "redirects to sign-in when signed out" do
    get timesheet_path

    expect(response).to redirect_to(new_user_session_path)
  end

  context "with the timesheet switch off" do
    it "refuses an employee and a manager, and stores no timesheet" do
      [ me, create(:user, :manager) ].each do |user|
        sign_in user
        get timesheet_path

        expect(flash[:alert]).to eq("Non autorisé·e."), user.role
      end
      expect(Timesheet.count).to eq(0)
    end

    it "hides the nav link from an employee" do
      sign_in me
      get my_services_path

      expect(nav_links_to_timesheet?).to be(false)
    end

    %i[admin super_admin].each do |role|
      it "opens the timesheet and shows the nav link to a#{'n' if role == :admin} #{role}" do
        sign_in user_for(role)
        get timesheet_path

        expect(response).to have_http_status(:ok)
        expect(nav_links_to_timesheet?).to be(true)
      end
    end
  end

  context "with the timesheet switch on" do
    before do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in me
    end

    it "opens my timesheet on the current period" do
      get timesheet_path

      expect(response).to have_http_status(:ok)
      expect(nav_links_to_timesheet?).to be(true)
      expect(Timesheet.sole).to have_attributes(user_id: me.id, starts_on: Date.new(2027, 1, 3))
    end

    it "opens an earlier period, but nothing before 20 December 2026" do
      get timesheet_path(periode: "2026-12-25")
      get timesheet_path(periode: "2026-11-08")

      expect(response).to have_http_status(:ok)
      expect(Timesheet.where(user: me).pluck(:starts_on)).to eq([ Date.new(2026, 12, 20) ])
    end

    it "puts every total in the top bar, by pay category, with each week" do
      prive = create(:fliip_service)
      semi = create(:fliip_service, service_definition: create(:service_definition, pay_category: :semi_prive))
      create(:session, user: me, fliip_service: prive).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      create(:session, user: me, fliip_service: semi, duration: 0.5, semi_prive_group_required: false).update_columns(occurred_at: Time.zone.local(2027, 1, 12, 9, 0))
      create(:consultation, user: me, occurred_at: Time.zone.local(2027, 1, 12, 10, 0))

      get timesheet_path

      expect(tiles["Ent. privé"]).to eq([ "2", "1", "1" ])
      expect(tiles["Semi-privé"]).to eq([ "0,5", "0", "0,5" ])
      expect(tiles["Admin"]).to eq([ "0", "0", "0" ])
      expect(tiles["Total"]).to eq([ "2,5", "1", "1,5" ])
    end

    it "lists all 14 days in order under a band per week" do
      get timesheet_path

      sheet = Nokogiri::HTML(response.body).at_css("table.ts")
      expect(sheet.css(".ts__week span").map { |band| band.text.squish })
        .to eq([ "Semaine 1 du 03/01/2027 au 09/01/2027", "Semaine 2 du 10/01/2027 au 16/01/2027" ])
      expect(sheet.css("tbody.ts__day th.ts__date").map { |date| date.text.squish })
        .to eq((Date.new(2027, 1, 3)..Date.new(2027, 1, 16)).map { |d| "#{I18n.l(d, format: '%a')} #{d.strftime('%d/%m')}" })
    end

    it "lets me type entered hours for the days up to today, and adds them to the totals" do
      Timesheet.for(me, PayPeriod.new(Date.new(2027, 1, 3))).enter_hours(worked_on: Date.new(2027, 1, 4), column: :dossiers, hours: "1,5")

      get timesheet_path

      inputs = Nokogiri::HTML(response.body).css("table.ts input.grid-cell")
      expect(inputs.map { |input| input["aria-label"] }.uniq.size).to eq(16) # 4 days × Admin, CEG, Comptoir, Dossiers
      expect(inputs.map { |input| input["aria-label"][/\d+\/\d+/] }.uniq).to eq(%w[03/01 04/01 05/01 06/01])
      expect(inputs.find { |input| input["aria-label"] == "Dossiers, lun. 04/01" }["value"]).to eq("1,5")
      expect(tiles["Ent. privé"]).to eq([ "1,5", "1,5", "0" ])
    end

    it "shows a period past the Sunday after it read-only" do
      get timesheet_path(periode: "2026-12-20")

      expect(Nokogiri::HTML(response.body).css("table.ts input.grid-cell")).to be_empty
    end

    it "lists a day's séances and consultations in the row under it, without unconfirmed markers" do
      service = create(:fliip_service)
      create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      create(:consultation, user: me, first_name: "Prospère", occurred_at: Time.zone.local(2027, 1, 5, 10, 0))

      get timesheet_path

      expect(day_rows("2027-01-05").map { |row| row[1..2] }).to eq([ [ service.fliip_user.full_name, "Privé" ], [ "Prospère #{Consultation.last.last_name}".strip, "Consultation" ] ])
      expect(Nokogiri::HTML(response.body).css("[title='Non confirmée']")).to be_empty
    end

    it "starts the sheet with an « Ajustements » row above week 1 once timesheet_corrections is on" do
      FeatureSwitch.turn_on!(:timesheet_corrections)
      get timesheet_path

      sheet = Nokogiri::HTML(response.body).at_css("table.ts")
      adjust = sheet.at_css("tr.ts__adjust")
      expect(adjust.at_css("th").text.strip).to start_with("Ajustements")
      expect(sheet.css("tr").index(adjust)).to be < sheet.css("tr").index(sheet.at_css(".ts__week"))
    end

    it "has no « Ajustements » row while timesheet_corrections is off" do
      get timesheet_path

      expect(Nokogiri::HTML(response.body).at_css("tr.ts__adjust")).to be_nil
    end

    it "lists a day's séances and consultations in time order" do
      service = create(:fliip_service)
      create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 11, 0))
      create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 8, 0))
      create(:consultation, user: me, occurred_at: Time.zone.local(2027, 1, 5, 9, 30))

      get timesheet_path

      times = Nokogiri::HTML(response.body).css("#jour-2027-01-05 .ts-item__time").map(&:text)
      expect(times).to eq(%w[08:00 09:30 11:00])
    end

    it "shows a 30-minute consultation as 30 min" do
      create(:consultation, user: me, duration: 0.5, occurred_at: Time.zone.local(2027, 1, 5, 10, 0))

      get timesheet_path

      expect(day_rows("2027-01-05").first[2..3]).to eq([ "Consultation", "30 min" ])
    end

    it "shows a séance with no pay category as Privé" do
      service = create(:fliip_service)
      create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      service.service_definition.update_columns(pay_category: nil)

      get timesheet_path

      expect(day_rows("2027-01-05").first[2..3]).to eq([ "Privé", "1 h" ])
      expect(day_detail("2027-01-05")).not_to include("À définir")
    end
  end

  context "as an admin" do
    let(:admin) { create(:user, :admin) }

    before { sign_in admin }

    it "marks a missing pay category, never an unconfirmed séance" do
      service = create(:fliip_service)
      create(:session, user: admin, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      service.service_definition.update_columns(pay_category: nil)

      get timesheet_path

      expect(day_detail("2027-01-05")).to include("À définir")
      expect(day_detail("2027-01-05")).not_to include("NC")
      expect(Nokogiri::HTML(response.body).css("[title='Non confirmée']")).to be_empty
    end

    it "shows a semi-privé group as one line with its clients, without unconfirmed markers" do
      group = create(:semi_prive_group, size: 3, trainer: admin, occurred_at: Time.zone.local(2027, 1, 5, 9, 0))

      get timesheet_path

      expect(Nokogiri::HTML(response.body).css("#jour-2027-01-05 .ts-item").size).to eq(1)
      expect(day_detail("2027-01-05")).to include(*group.sessions.map { |s| s.fliip_user.full_name })
      expect(day_rows("2027-01-05").first[2..3]).to eq([ "Semi-privé · 3 client·es", "1 h" ])
      expect(day_detail("2027-01-05")).not_to include("NC")
    end
  end

  context "with hh:mm under the hours" do
    before do
      FeatureSwitch.turn_on!(:timesheet)
      Timesheet.for(me, PayPeriod.new(Date.new(2027, 1, 3))).enter_hours(worked_on: Date.new(2027, 1, 4), column: :admin, hours: "1,1")
    end

    def hhmm_lines
      Nokogiri::HTML(response.body).css(".ts-hhmm").map(&:text)
    end

    it "shows an employee decimal hours alone while timesheet_hhmm is off" do
      sign_in me

      get timesheet_path

      expect(hhmm_lines).to be_empty
      expect(tiles["Admin"]).to eq([ "1,1", "1,1", "0" ])
    end

    it "puts each hour's hh:mm under it once timesheet_hhmm is on, and keeps entry decimal" do
      FeatureSwitch.turn_on!(:timesheet_hhmm)
      sign_in me

      get timesheet_path

      page = Nokogiri::HTML(response.body)
      expect(page.at_css(".timesheet-tile__value").children.first.text).to eq("1,1")
      expect(page.at_css(".timesheet-tile__value .ts-hhmm").text).to eq("1h06")
      expect(page.css(".timesheet-tile").find { |tile| tile.text.include?("CEG") }.css(".ts-hhmm").map(&:text)).to eq(%w[0h00 0h00 0h00])
      expect(page.at_css("#ts-total-2027-01-04 .ts-hhmm").text).to eq("1h06")
      expect(page.css("table.ts input.grid-cell").find { |input| input["aria-label"] == "Admin, lun. 04/01" }["value"]).to eq("1,1")
      expect(page.at_css("#ts-cell-2027-01-04-admin .ts-hhmm")).to be_nil
    end
  end

  def day_detail(date)
    Nokogiri::HTML(response.body).css("#jour-#{date} .ts-item").map(&:text).join(" ").squish
  end

  # A day panel's séances and consultations: [[Heure, Client, Type, Durée, Résultat], …].
  def day_rows(date)
    Nokogiri::HTML(response.body).css("#jour-#{date} tr.ts-item").map { |row| row.css("td").map { |td| td.text.squish } }
  end

  # { label => [period, week 1, week 2] } from the top bar.
  def tiles
    Nokogiri::HTML(response.body).css(".timesheet-tile").to_h do |tile|
      [ tile.at_css(".timesheet-tile__label").text,
        [ tile.at_css(".timesheet-tile__value").text ] + tile.css(".timesheet-tile__weeks dd:not(.timesheet-tile__share)").map(&:text) ]
    end
  end

  # ENG-243: the grid and its panel.
  describe "the day panel" do
    def page
      Nokogiri::HTML(response.body)
    end

    def panel(date)
      page.at_css("section.ts-panel__sheet#jour-#{date}")
    end

    shared_examples "a timesheet with day panels" do
      it "has no Notes column, links each date to its panel and renders every panel closed, with the journal shown" do
        get path

        expect(page.css("table.ts thead th").map { |th| th.text.squish }).not_to include("Notes")
        link = page.at_css("tbody.ts__day a.ts__open[aria-controls='jour-2027-01-05']")
        expect(link["href"]).to include("jour=2027-01-05")
        expect(page.css("section.ts-panel__sheet[data-key^='2027-']").size).to eq(14)
        expect(page.css("section.ts-panel__sheet[data-key^='2027-']:not([hidden])")).to be_empty
        expect(page.at_css(".ts-panel__journal")["hidden"]).to be_nil
        expect(page.at_css(".ts-panel__journal #timesheet_log h2").text).to eq("Journal des modifications")
      end

      it "opens a day from `?jour=`, and ignores a day outside the period" do
        get path, params: { jour: "2027-01-05" }

        expect(panel("2027-01-05")["hidden"]).to be_nil
        expect(panel("2027-01-05").at_css("h2").text).to eq("Mardi 5 janvier")
        expect(page.at_css(".ts-panel__journal")["hidden"]).not_to be_nil
        expect(page.at_css("[data-controller='timesheet-panel']")["data-timesheet-panel-open-value"]).to eq("2027-01-05")

        get path, params: { jour: "2027-02-01" }
        expect(page.at_css("[data-controller='timesheet-panel']")["data-timesheet-panel-open-value"]).to eq("")

        get path, params: { jour: "n'importe quoi" }
        expect(response).to have_http_status(:ok)
      end
    end

    context "as an employee on my own timesheet" do
      before do
        FeatureSwitch.turn_on!(:timesheet)
        sign_in me
      end

      let(:path) { timesheet_path }

      it_behaves_like "a timesheet with day panels"

      it "marks a day's séances in its date cell and lists them in its panel, with its total and mix" do
        service = create(:fliip_service)
        create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
        create(:consultation, user: me, occurred_at: Time.zone.local(2027, 1, 5, 10, 0), present: false)

        get timesheet_path

        expect(page.at_css("#ts-marks-2027-01-05 .ts__mark").text.squish).to eq("2 séances ou consultations")
        expect(panel("2027-01-05").at_css("#ts-day-summary-2027-01-05").text.squish).to eq("2 h · Privé 2")
        expect(day_rows("2027-01-05").map(&:first)).to eq(%w[09:00 10:00])
        expect(day_rows("2027-01-05").last.last).to eq("Absent·e")
        expect(panel("2027-01-06").text).to include("Aucune séance ni consultation.")
      end

      it "offers to add a note in each open day's panel" do
        get timesheet_path

        expect(panel("2027-01-05").at_css("#notes-2027-01-05 form[action='#{timesheet_notes_path}'] textarea")).to be_present
      end

      it "has no « Ajustements » panel while timesheet_corrections is off, even from `?jour=`" do
        get timesheet_path(jour: "ajustements")

        expect(page.at_css("#ajustements-panel")).to be_nil
        expect(page.at_css("[data-controller='timesheet-panel']")["data-timesheet-panel-open-value"]).to eq("")
      end
    end

    context "as an admin on someone's timesheet" do
      before { sign_in create(:user, :admin) }

      let(:path) { timesheet_path(personnel: me) }

      it_behaves_like "a timesheet with day panels"

      it "has the « Ajustements » row and panel, opened from `?jour=ajustements`" do
        get timesheet_path(personnel: me, jour: "ajustements")

        expect(page.at_css("tr.ts__adjust a.ts__open")["href"]).to eq(timesheet_path(personnel: me, periode: "2027-01-03", jour: "ajustements"))
        expect(page.at_css("#ajustements-panel")["hidden"]).to be_nil
        expect(page.css("#timesheet_correction_form select option").size).to eq(Timesheet::COLUMNS.size)
      end
    end
  end

  context "the entry deadline note" do
    def deadline_note
      Nokogiri::HTML(response.body).at_css(".timesheet-deadline")&.text&.squish
    end

    before { FeatureSwitch.turn_on!(:timesheet) }

    it "tells the owner of an open timesheet they have until the Sunday after the period" do
      sign_in me
      get timesheet_path

      expect(deadline_note).to eq("Vous avez jusqu'au dimanche 17 janvier à minuit pour entrer vos heures et vos notes.")
    end

    it "is gone once the timesheet is past its Sunday" do
      sign_in me
      get timesheet_path(periode: "2026-12-20")

      expect(deadline_note).to be_nil
    end

    it "isn't shown on someone else's timesheet, or on an admin's own" do
      admin = create(:user, :admin)
      sign_in admin
      get timesheet_path(personnel: me)
      expect(deadline_note).to be_nil

      get timesheet_path
      expect(deadline_note).to be_nil
    end
  end
end
