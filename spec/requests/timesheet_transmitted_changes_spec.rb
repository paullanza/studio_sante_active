require "rails_helper"
require "csv"

# A super admin's change to a Transmise timesheet (ENG-230, ADR 0004).
RSpec.describe "Changes to a Transmise timesheet", type: :request do
  before { travel_to Time.zone.local(2027, 1, 6, 12, 0) } # after the first period's transmission

  let(:period) { PayPeriod.new(PayPeriod::FIRST_KEPT) }
  # On staff before the period, so the period's lists and downloads include them.
  let(:owner) { create(:user, first_name: "Julie", last_name: "Tremblay", created_at: Time.zone.local(2026, 12, 1)) }
  let(:super_admin) { create(:user, :super_admin, first_name: "Sophie", last_name: "Lavoie") }
  let(:monday) { Date.new(2026, 12, 21) }
  let(:turbo) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }
  let(:timesheet) do
    Timesheet.for(owner, period).tap do |sheet|
      sheet.enter_hours(worked_on: monday, column: :admin, hours: "2")
      sheet.close!
      sheet.transmit!(by: create(:user, :admin))
    end
  end

  def change(sheet = timesheet, column: "admin", after: "1,5", reason: "Faute de frappe", headers: {})
    post timesheet_transmitted_changes_path(sheet),
         params: { timesheet_log_entry: { day: monday.iso8601, column: column, after: after, reason: reason } }, headers: headers
  end

  def page
    Nokogiri::HTML(response.body)
  end

  def admin_hours
    Timesheet.find(timesheet.id).hours[:admin]
  end

  it "redirects to sign-in when signed out" do
    change

    expect(response).to redirect_to(new_user_session_path)
    expect(admin_hours).to eq(2.0)
  end

  context "as a super admin" do
    before { sign_in super_admin }

    it "saves the change, back on the timesheet, which stays Transmise" do
      change

      expect(response).to redirect_to(timesheet_path(personnel: owner, periode: period.to_param))
      expect(flash[:notice]).to eq("Modification enregistrée.")
      expect(admin_hours).to eq(1.5)
      expect(timesheet.reload).to be_transmise
    end

    it "changes a saved computed figure" do
      change(column: "semi_present", after: "1")

      expect(Timesheet.find(timesheet.id).hours[:semi_present]).to eq(1.0)
    end

    it "refuses a change without a reason, drawing the form again with its error" do
      change(reason: "", headers: turbo)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.media_type).to eq(Mime[:turbo_stream])
      expect(page.at_css("details#timesheet_transmitted_change[open]")).to be_present
      expect(admin_hours).to eq(2.0)
      expect(timesheet.transmitted_changes).to be_empty
    end

    it "refuses it without Turbo too, with the reason in the flash" do
      change(reason: "")

      expect(response).to redirect_to(timesheet_path(personnel: owner, periode: period.to_param))
      expect(flash[:alert]).to include("Raison")
      expect(admin_hours).to eq(2.0)
    end

    it "refuses a timesheet that isn't Transmise" do
      open_one = Timesheet.for(owner, PayPeriod.new(Date.new(2027, 1, 3)))

      change(open_one)

      expect(flash[:alert]).to be_present
      expect(open_one.log_entries).to be_empty
    end

    it "shows the form on a Transmise timesheet only" do
      timesheet
      get timesheet_path(personnel: owner, periode: period.to_param)
      expect(page.at_css("#timesheet_transmitted_change form")).to be_present

      get timesheet_path(personnel: owner, periode: "2027-01-03")
      expect(page.at_css("#timesheet_transmitted_change")).to be_nil
    end
  end

  %i[admin manager].each do |role|
    it "refuses a#{'n' if role == :admin} #{role}, with every switch on" do
      FeatureSwitch::NAMES.each { |name| FeatureSwitch.turn_on!(name) }
      sign_in create(:user, role)

      change

      expect(flash[:alert]).to be_present
      expect(admin_hours).to eq(2.0)
      get timesheet_path(personnel: owner, periode: period.to_param)
      expect(page.at_css("#timesheet_transmitted_change")).to be_nil
    end
  end

  it "refuses the owner" do
    FeatureSwitch.turn_on!(:timesheet)
    sign_in owner

    change

    expect(flash[:alert]).to be_present
    expect(admin_hours).to eq(2.0)
  end

  it "shows each change at the top of the timesheet to its owner: who, when, what and why" do
    timesheet.change_transmitted(worked_on: monday, column: :admin, hours: "1,5", reason: "Faute de frappe", by: super_admin)
    timesheet.change_transmitted(worked_on: monday, column: :prive_present, hours: "1", reason: "Séance oubliée", by: super_admin)
    FeatureSwitch.turn_on!(:timesheet)
    sign_in owner

    get timesheet_path(periode: period.to_param)

    messages = page.css(".timesheet-changes .alert").map { |alert| alert.text.squish }
    expect(messages.size).to eq(2)
    expect(messages.first).to include("Sophie Lavoie", "06/01/2027", "Ent. privé, Présent, lun. 21/12 : 0 → 1", "Séance oubliée")
    expect(messages.last).to include("Admin, lun. 21/12 : 2 → 1,5", "Faute de frappe")
    expect(page.at_css("#timesheet_transmitted_change")).to be_nil
  end

  it "shows the changed figures in both payroll CSV downloads" do
    timesheet.change_transmitted(worked_on: monday, column: :admin, hours: "1,5", reason: "Faute de frappe", by: super_admin)
    timesheet.change_transmitted(worked_on: monday, column: :prive_present, hours: "0,75", reason: "Séance oubliée", by: super_admin)
    sign_in super_admin

    get weekly_timesheets_csv_path(periode: period.to_param)
    weekly = CSV.parse(response.body).select { |row| row.first == "Julie Tremblay" }

    expect(weekly).to eq([
      [ "Julie Tremblay", "1", "2026-12-20", "2026-12-26", "1.50", "0.00", "0.00", "0.75", "0.00", "0.00", "2.25", "Transmise" ],
      [ "Julie Tremblay", "2", "2026-12-27", "2027-01-02", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "0.00", "Transmise" ]
    ])

    get period_timesheets_csv_path(periode: period.to_param)
    totals = CSV.parse(response.body).find { |row| row.first == "Julie Tremblay" }

    expect(totals).to eq([ "Julie Tremblay", "2026-12-20", "2027-01-02", "1.50", "0.00", "0.00", "0.75", "0.00", "0.00", "2.25", "Transmise" ])
  end
end
