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

    it "lists a day's séances and consultations, without unconfirmed markers" do
      service = create(:fliip_service)
      create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      create(:consultation, user: me, first_name: "Prospère", occurred_at: Time.zone.local(2027, 1, 5, 10, 0))

      get timesheet_path

      expect(day_detail).to include(service.fliip_user.full_name, "Consultation · Prospère")
      expect(response.body).not_to include("non confirmée", "Non confirmée")
    end

    it "shows a séance with no pay category as Entraînement privé" do
      service = create(:fliip_service)
      create(:session, user: me, fliip_service: service).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
      service.service_definition.update_columns(pay_category: nil)

      get timesheet_path

      expect(day_detail).to include("Entraînement privé · 1 h")
      expect(day_detail).not_to include("Catégorie à définir")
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

      expect(day_detail).to include("Catégorie à définir", "Non confirmée")
    end
  end

  def day_detail
    Nokogiri::HTML(response.body).css("details.ts-day .ts-item").map(&:text).join(" ")
  end
end
