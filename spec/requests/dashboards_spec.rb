require "rails_helper"

RSpec.describe "Dashboard", type: :request do
  before { travel_to Time.zone.local(2026, 12, 6, 12) }

  let(:employee) { create(:user) }

  # One of the employee's services, `used` séances out of 10 recorded by an adjustment.
  def service_for(user, client_name:, used: 1, start: 50.days.ago, ends: 50.days.from_now)
    create(:fliip_service, fliip_user: create(:fliip_user, user_firstname: client_name, user_lastname: "Test"),
                           start_date: start.to_date, expire_date: ends.to_date).tap do |s|
      create(:service_usage_adjustment, :paid_used, fliip_service: s, user: user, amount: used)
    end
  end

  it "sends a signed-out visitor to sign in" do
    get dashboard_path

    expect(response).to redirect_to(new_user_session_path)
  end

  %i[employee manager admin super_admin].each do |role|
    it "opens for a #{role}" do
      sign_in user_for(role)

      get dashboard_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Mes services") # the services section's heading
    end
  end

  it "redirects the old admin and manager dashboards" do
    sign_in employee

    get "/admin/dashboard"
    expect(response).to redirect_to("/dashboard")
    get "/manager/dashboard"
    expect(response).to redirect_to("/dashboard")
  end

  context "with services to follow" do
    before do
      sign_in employee
      service_for(employee, client_name: "Retard", used: 1)
      service_for(employee, client_name: "Alheure", used: 6)
      service_for(create(:user), client_name: "Autrui", used: 1)
    end

    it "lists the employee's own services only" do
      get dashboard_path

      expect(response.body).to include("Retard Test", "Alheure Test")
      expect(response.body).not_to include("Autrui Test")
    end

    it "keeps only the services a tile filters on" do
      get dashboard_path(filtre: "retard")

      expect(response.body).to include("Retard Test")
      expect(response.body).not_to include("Alheure Test")
    end

    it "ignores an unknown filter" do
      get dashboard_path(filtre: "nimporte")

      expect(response.body).to include("Retard Test", "Alheure Test")
    end
  end
end
