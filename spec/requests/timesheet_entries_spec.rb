require "rails_helper"

RSpec.describe "Entered hours on « Feuille de temps »", type: :request do
  before { travel_to Time.zone.local(2027, 1, 6, 12, 0) } # in the period of 3–16 Jan 2027

  let(:me) { create(:user) }
  let(:period) { PayPeriod.new(Date.new(2027, 1, 3)) }
  let(:timesheet) { Timesheet.for(me, period) }

  def enter(sheet, worked_on, hours, column: "admin", as: :turbo_stream)
    headers = as == :turbo_stream ? { "Accept" => "text/vnd.turbo-stream.html, text/html" } : {}
    patch timesheet_entries_path(sheet), params: { timesheet_entry: { worked_on: worked_on, column: column, hours: hours } }, headers: headers
  end

  def entered(sheet = timesheet)
    TimesheetEntry.where(timesheet: sheet).pluck(:worked_on, :column, :hours).map { |d, c, h| [ d.iso8601, c, h.to_f ] }
  end

  it "redirects to sign-in when signed out" do
    enter(timesheet, "2027-01-05", "1")

    expect(response).to redirect_to(new_user_session_path)
    expect(entered).to be_empty
  end

  context "with the timesheet switch on" do
    before do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in me
    end

    it "saves my hours in place, comma or point" do
      enter(timesheet, "2027-01-05", "1,25")
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq(Mime[:turbo_stream])

      enter(timesheet, "2027-01-06", "0.5", column: "dossiers")

      expect(entered).to contain_exactly([ "2027-01-05", "admin", 1.25 ], [ "2027-01-06", "dossiers", 0.5 ])
    end

    it "clears a cell left blank" do
      timesheet.enter_hours(worked_on: Date.new(2027, 1, 5), column: :ceg, hours: "2")

      enter(timesheet, "2027-01-05", "", column: "ceg")

      expect(response).to have_http_status(:ok)
      expect(entered).to be_empty
    end

    it "goes back to the timesheet without Turbo" do
      enter(timesheet, "2027-01-05", "2", as: :html)

      expect(response).to redirect_to(timesheet_path(periode: "2027-01-03"))
      expect(entered).to eq([ [ "2027-01-05", "admin", 2.0 ] ])
    end

    it "refuses a value that isn't hours, with the reason in French" do
      enter(timesheet, "2027-01-05", "1,125")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(entered).to be_empty

      enter(timesheet, "2027-01-05", "-1", as: :html)
      expect(flash[:alert]).to eq("Admin, mar. 05/01 : doit être un nombre positif avec au plus deux décimales (ex. 1,25)")
    end

    it "refuses a day after today" do
      enter(timesheet, "2027-01-07", "1")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(entered).to be_empty
    end

    it "refuses a computed column" do
      enter(timesheet, "2027-01-05", "1", column: "prive_present")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(entered).to be_empty
    end

    it "refuses an earlier period after the end of the Sunday after it" do
      earlier = Timesheet.for(me, PayPeriod.new(Date.new(2026, 12, 20)))

      enter(earlier, "2026-12-28", "1", as: :html)

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(entered(earlier)).to be_empty
    end

    it "refuses someone else's timesheet" do
      theirs = Timesheet.for(create(:user), period)

      enter(theirs, "2027-01-05", "1", as: :html)

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(entered(theirs)).to be_empty
    end
  end

  context "with hh:mm under the hours (timesheet_hhmm on)" do
    before do
      FeatureSwitch.turn_on!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_hhmm)
      sign_in me
    end

    it "redraws the day's total with its hh:mm and keeps the cell decimal" do
      enter(timesheet, "2027-01-05", "1,1")

      page = Nokogiri::HTML(response.body)
      total = page.at_css("turbo-stream[target='ts-total-2027-01-05'] template")
      expect(Nokogiri::HTML.fragment(total.inner_html).at_css(".ts-hhmm").text).to eq("1h06")
      expect(page.at_css("turbo-stream[target='ts-cell-2027-01-05-admin'] input.grid-cell")["value"]).to eq("1,1")
    end
  end

  context "with the timesheet switch off" do
    it "refuses an employee" do
      sign_in me
      enter(timesheet, "2027-01-05", "1", as: :html)

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(entered).to be_empty
    end

    it "lets an admin enter hours on their own timesheet" do
      admin = create(:user, :admin)
      sign_in admin
      sheet = Timesheet.for(admin, period)

      enter(sheet, "2027-01-05", "1")

      expect(response).to have_http_status(:ok)
      expect(entered(sheet)).to eq([ [ "2027-01-05", "admin", 1.0 ] ])
    end
  end

  # ENG-243: the day's panel shows its total and mix too.
  it "draws the day's total and mix in its panel again" do
    FeatureSwitch.turn_on!(:timesheet)
    sign_in me
    timesheet.enter_hours(worked_on: Date.new(2027, 1, 5), column: :ceg, hours: "1")

    enter(timesheet, "2027-01-05", "1,5")

    summary = Nokogiri::HTML(response.body).at_css("turbo-stream[target='ts-day-summary-2027-01-05'] template")
    expect(Nokogiri::HTML.fragment(summary.inner_html).text.squish).to eq("2,5 h · Admin 1,5 · CEG 1")
  end
end
