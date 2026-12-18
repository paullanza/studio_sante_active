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

      expect(day_detail("2027-01-05")).to include(service.fliip_user.full_name, "Consultation · Prospère")
      expect(Nokogiri::HTML(response.body).css("[title='Non confirmée']")).to be_empty
    end

    it "starts the sheet with an empty « Ajustements » row" do
      get timesheet_path

      sheet = Nokogiri::HTML(response.body).at_css("table.ts")
      adjust = sheet.at_css("tr.ts__adjust")
      expect(adjust.at_css("th").text.strip).to eq("Ajustements")
      expect(sheet.css("tr").index(adjust)).to be < sheet.css("tr").index(sheet.at_css(".ts__week"))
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

    it "shows a séance with no pay category as Privé" do
      service = create(:fliip_service)
      create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      service.service_definition.update_columns(pay_category: nil)

      get timesheet_path

      expect(day_detail("2027-01-05")).to include("Privé · 1 h")
      expect(day_detail("2027-01-05")).not_to include("À définir")
    end
  end

  context "as an admin" do
    let(:admin) { create(:user, :admin) }

    before { sign_in admin }

    it "marks unconfirmed séances and a missing pay category" do
      service = create(:fliip_service)
      create(:session, user: admin, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      service.service_definition.update_columns(pay_category: nil)

      get timesheet_path

      expect(day_detail("2027-01-05")).to include("À définir", "NC")
      expect(Nokogiri::HTML(response.body).css("#jour-2027-01-05 [title='Non confirmée']").size).to eq(1)
    end

    it "shows a semi-privé group as one line with its clients, without unconfirmed markers" do
      group = create(:semi_prive_group, size: 3, trainer: admin, occurred_at: Time.zone.local(2027, 1, 5, 9, 0))

      get timesheet_path

      expect(Nokogiri::HTML(response.body).css("#jour-2027-01-05 .ts-item").size).to eq(1)
      expect(day_detail("2027-01-05")).to include(*group.sessions.map { |s| s.fliip_user.full_name }, "Semi-privé · 3 client·es · 1 h")
      expect(day_detail("2027-01-05")).not_to include("NC")
    end
  end

  context "with the « Décimal / hh:mm » switch" do
    # « 1 h 06 » as the helper writes it, with narrow no-break spaces.
    def hhmm(text) = text.tr(" ", TimesheetsHelper::HHMM_SPACE)

    before { FeatureSwitch.turn_on!(:timesheet) }

    def hours_switch?
      Nokogiri::HTML(response.body).css("form[action='#{timesheet_hours_format_path}']").any?
    end

    it "hides it from an employee while timesheet_hhmm is off, even with hh:mm saved" do
      Timesheet.for(me, PayPeriod.new(Date.new(2027, 1, 3))).enter_hours(worked_on: Date.new(2027, 1, 4), column: :admin, hours: "1,1")
      sign_in me
      cookies[:timesheet_hours] = "hhmm"

      get timesheet_path

      expect(hours_switch?).to be(false)
      expect(tiles["Admin"]).to eq([ "1,1", "1,1", "0" ])
    end

    it "shows it to an admin while timesheet_hhmm is off" do
      sign_in create(:user, :admin)

      get timesheet_path

      expect(hours_switch?).to be(true)
    end

    it "reads every hour shown as hh:mm once chosen, and keeps entry decimal" do
      FeatureSwitch.turn_on!(:timesheet_hhmm)
      Timesheet.for(me, PayPeriod.new(Date.new(2027, 1, 3))).enter_hours(worked_on: Date.new(2027, 1, 4), column: :admin, hours: "1,1")
      sign_in me
      patch timesheet_hours_format_path, params: { format_heures: "hhmm" }

      get timesheet_path

      page = Nokogiri::HTML(response.body)
      expect(hours_switch?).to be(true)
      expect(page.at_css("input[name=format_heures][value=hhmm]")["checked"]).to be_present
      expect(tiles["Admin"]).to eq([ hhmm("1 h 06"), hhmm("1 h 06"), hhmm("0 h 00") ])
      expect(page.at_css("##{ApplicationController.helpers.timesheet_day_total_id(Date.new(2027, 1, 4))}").text).to eq(hhmm("1 h 06"))
      expect(page.at_css("tr.ts__adjust .ts__total").text).to eq(hhmm("0 h 00"))
      expect(page.css("table.ts input.grid-cell").find { |input| input["aria-label"] == "Admin, lun. 04/01" }["value"]).to eq("1,1")
    end
  end

  def day_detail(date)
    Nokogiri::HTML(response.body).css("#jour-#{date} .ts-item").map(&:text).join(" ").squish
  end

  # { label => [period, week 1, week 2] } from the top bar.
  def tiles
    Nokogiri::HTML(response.body).css(".timesheet-tile").to_h do |tile|
      [ tile.at_css(".timesheet-tile__label").text, [ tile.at_css(".timesheet-tile__value").text ] + tile.css(".timesheet-tile__weeks dd").map(&:text) ]
    end
  end
end
