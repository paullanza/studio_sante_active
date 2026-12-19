require "rails_helper"
require "csv"

# The payroll CSV downloads on « Feuilles de temps » (ENG-227).
RSpec.describe "Payroll CSV downloads", type: :request do
  before { travel_to Time.zone.local(2027, 1, 6, 12, 0) } # in the period of 3–16 Jan 2027

  let(:admin) { create(:user, :admin, first_name: "Zoé", last_name: "Zed") }
  let(:trainer) { create(:user, first_name: "Julie", last_name: "Tremblay") }
  let(:colleague) { create(:user, first_name: "Marc", last_name: "Bouchard") }
  let(:period) { PayPeriod.new(Date.new(2027, 1, 3)) }

  let(:weekly_headers) do
    [ "Nom", "Semaine", "Début", "Fin", "Admin", "CEG", "Comptoir", "Entraînement privé", "Semi-privé", "Services spéciaux", "Total", "Statut" ]
  end
  let(:period_headers) do
    [ "Nom", "Début", "Fin", "Admin", "CEG", "Comptoir", "Entraînement privé", "Semi-privé", "Services spéciaux", "Total", "Statut" ]
  end

  def csv
    CSV.parse(response.body)
  end

  def service_in(category)
    definition = create(:service_definition, paid_sessions: 20, free_sessions: 5, pay_category: category)
    create(:fliip_service, service_definition: definition, service_id: definition.service_id)
  end

  def seance(user, service, time, **attrs)
    create(:session, fliip_service: service, user: user, semi_prive_group_required: false, **attrs)
      .tap { |s| s.update_columns(occurred_at: time) }
  end

  # Julie: a private séance and CEG in week 1, a consultation (absent) and
  # Dossiers in week 2, a special service in week 2. Marc: Admin in week 1.
  def fill_period
    seance(trainer, service_in(:entrainement_prive), Time.zone.local(2027, 1, 5, 9, 0))
    seance(trainer, service_in(:semi_prive), Time.zone.local(2027, 1, 5, 10, 0), duration: 0.5)
    seance(trainer, service_in(:services_speciaux), Time.zone.local(2027, 1, 11, 9, 0))
    create(:consultation, user: trainer, occurred_at: Time.zone.local(2027, 1, 12, 10, 0), present: false)
    Timesheet.for(trainer, period).enter_hours(worked_on: Date.new(2027, 1, 4), column: :ceg, hours: "1,5")
    Timesheet.for(trainer, period).enter_hours(worked_on: Date.new(2027, 1, 4), column: :dossiers, hours: "0,25")
    Timesheet.for(colleague, period).enter_hours(worked_on: Date.new(2027, 1, 5), column: :admin, hours: "3")
  end

  # The period page's rows, as numbers, without the hh:mm line:
  # { name => [[Admin, …, Total], [week 2]] }.
  def page_rows
    Nokogiri::HTML(response.body).css("tbody.timesheet-period__staff").to_h do |body|
      [ body.at_css(".timesheet-period__name a").text,
        body.css("tr").map { |tr| tr.css("td.numeric").map { |td| td.xpath("text()").text.strip.tr(",", ".").to_f } } ]
    end
  end

  it "redirects to sign-in when signed out" do
    get weekly_timesheets_csv_path

    expect(response).to redirect_to(new_user_session_path)
  end

  context "as an admin" do
    before { sign_in admin }

    it "downloads two rows per staff member, in the page's order, named after the period" do
      fill_period

      get weekly_timesheets_csv_path(periode: "2027-01-03")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"]).to include("feuilles-de-temps-semaines-2027-01-03-au-2027-01-16.csv")
      expect(csv.first).to eq(weekly_headers)
      expect(csv.drop(1)).to eq([
        [ "Marc Bouchard", "1", "2027-01-03", "2027-01-09", "3.00", "0.00", "0.00", "0.00", "0.00", "0.00", "3.00", "Ouverte" ],
        [ "Marc Bouchard", "2", "2027-01-10", "2027-01-16", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "Ouverte" ],
        [ "Julie Tremblay", "1", "2027-01-03", "2027-01-09", "0.00", "1.50", "0.00", "1.25", "0.50", "0.00", "3.25", "Ouverte" ],
        [ "Julie Tremblay", "2", "2027-01-10", "2027-01-16", "0.00", "0.00", "0.00", "1.00", "0.00", "1.00", "2.00", "Ouverte" ],
        [ "Zoé Zed", "1", "2027-01-03", "2027-01-09", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "Ouverte" ],
        [ "Zoé Zed", "2", "2027-01-10", "2027-01-16", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "Ouverte" ]
      ])
    end

    it "downloads one row of period totals per staff member, named after the period" do
      fill_period

      get period_timesheets_csv_path(periode: "2027-01-03")

      expect(response).to have_http_status(:ok)
      expect(response.headers["Content-Disposition"]).to include("feuilles-de-temps-periode-2027-01-03-au-2027-01-16.csv")
      expect(csv.first).to eq(period_headers)
      expect(csv.drop(1)).to eq([
        [ "Marc Bouchard", "2027-01-03", "2027-01-16", "3.00", "0.00", "0.00", "0.00", "0.00", "0.00", "3.00", "Ouverte" ],
        [ "Julie Tremblay", "2027-01-03", "2027-01-16", "0.00", "1.50", "0.00", "2.25", "0.50", "1.00", "5.25", "Ouverte" ],
        [ "Zoé Zed", "2027-01-03", "2027-01-16", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "Ouverte" ]
      ])
    end

    it "carries the same figures as the period page" do
      fill_period

      get timesheets_path(periode: "2027-01-03")
      on_page = page_rows
      get weekly_timesheets_csv_path(periode: "2027-01-03")

      from_csv = csv.drop(1).group_by(&:first).transform_values { |rows| rows.map { |row| row[4..10].map(&:to_f) } }
      expect(from_csv).to eq(on_page)
    end

    it "sends a Transmise timesheet's saved figures, not the séances as they are now" do
      first = PayPeriod.new(Date.new(2026, 12, 20))
      late = seance(trainer, service_in(:entrainement_prive), Time.zone.local(2026, 12, 21, 9, 0))
      sheet = Timesheet.for(trainer, first)
      sheet.close!
      sheet.transmit!(by: admin)
      late.update_columns(duration: 2)

      get weekly_timesheets_csv_path(periode: "2026-12-20")

      expect(csv.find { |row| row[0] == "Julie Tremblay" && row[1] == "1" })
        .to eq([ "Julie Tremblay", "1", "2026-12-20", "2026-12-26", "0.00", "0.00", "0.00", "1.00", "0.00", "0.00", "1.00", "Transmise" ])
    end

    # Hours corrections (ENG-228): week 1, since the payroll software only
    # takes week 1 or 2; the period file's totals include them.
    it "adds hours corrections to week 1, and to the period totals" do
      fill_period
      sheet = Timesheet.for(trainer, period)
      create(:timesheet_correction, timesheet: sheet, column: "ceg", hours: 2, worked_on: Date.new(2026, 12, 30))
      create(:timesheet_correction, :computed, timesheet: sheet, column: "speciaux_present", hours: -0.5, worked_on: Date.new(2026, 12, 31))

      get weekly_timesheets_csv_path(periode: "2027-01-03")
      julie = csv.select { |row| row[0] == "Julie Tremblay" }
      expect(julie).to eq([
        [ "Julie Tremblay", "1", "2027-01-03", "2027-01-09", "0.00", "3.50", "0.00", "1.25", "0.50", "-0.50", "4.75", "Ouverte" ],
        [ "Julie Tremblay", "2", "2027-01-10", "2027-01-16", "0.00", "0.00", "0.00", "1.00", "0.00", "1.00", "2.00", "Ouverte" ]
      ])

      get period_timesheets_csv_path(periode: "2027-01-03")
      expect(csv.find { |row| row[0] == "Julie Tremblay" })
        .to eq([ "Julie Tremblay", "2027-01-03", "2027-01-16", "0.00", "3.50", "0.00", "2.25", "0.50", "0.50", "6.75", "Ouverte" ])

      get timesheets_path(periode: "2027-01-03")
      expect(page_rows.fetch("Julie Tremblay")).to eq(julie.map { |row| row[4..10].map(&:to_f) })
    end

    it "leaves out the super admins, like the page" do
      boss = create(:user, :super_admin)

      get period_timesheets_csv_path(periode: "2027-01-03")

      expect(csv.map(&:first)).not_to include(boss.full_name)
    end

    # ENG-243: the period page hides inactive staff without hours; the CSV keeps them.
    it "keeps inactive staff that the period page hides" do
      fill_period
      gone = create(:user, first_name: "Paul", last_name: "Parti", active: false)

      get period_timesheets_csv_path(periode: "2027-01-03")
      expect(csv.map(&:first)).to include("Paul Parti")

      get timesheets_path(periode: "2027-01-03")
      expect(page_rows.keys).not_to include(gone.full_name)
    end

    it "shows both downloads on the period page" do
      trainer

      get timesheets_path(periode: "2027-01-03")

      links = Nokogiri::HTML(response.body).css("a[download]").map { |a| [ a.text, a["href"] ] }
      expect(links).to eq([
        [ "Télécharger (semaines)", weekly_timesheets_csv_path(periode: "2027-01-03") ],
        [ "Télécharger (période)", period_timesheets_csv_path(periode: "2027-01-03") ]
      ])
    end
  end

  context "as a manager, switches on" do
    before do
      FeatureSwitch.turn_on!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_transmission)
      sign_in create(:user, :manager)
    end

    it "hides the downloads on the period page and refuses both routes" do
      get timesheets_path(periode: "2027-01-03")
      expect(Nokogiri::HTML(response.body).css("a[download]")).to be_empty

      [ weekly_timesheets_csv_path, period_timesheets_csv_path ].each do |path|
        get path
        expect(flash[:alert]).to eq("Non autorisé·e."), path
      end
    end
  end
end
