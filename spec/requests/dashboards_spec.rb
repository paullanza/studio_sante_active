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

  context "with the team (managers and above)" do
    let(:manager) { create(:user, :manager, first_name: "Gérante", last_name: "Test") }
    let(:trainer) { create(:user, first_name: "Entraîneur", last_name: "Test") }

    before do
      service_for(manager, client_name: "Mienne")
      service_for(trainer, client_name: "Sienne")
      sign_in manager
    end

    it "shows every trainer's services and a card per staff member" do
      get dashboard_path

      expect(response.body).to include("Mienne Test", "Sienne Test", "L'équipe")
      expect(response.body).to include(dashboard_path(entraineur: trainer.id))
    end

    it "narrows to one trainer" do
      get dashboard_path(entraineur: trainer.id)

      expect(response.body).to include("Sienne Test")
      expect(response.body).not_to include("Mienne Test")
    end

    it "shows only the viewer's own services with ?vue=moi" do
      get dashboard_path(vue: "moi")

      expect(response.body).to include("Mienne Test")
      expect(response.body).not_to include("Sienne Test")
    end

    it "keeps the trainer in the tiles' links" do
      get dashboard_path(entraineur: trainer.id)

      hrefs = Nokogiri::HTML(response.body).css("a.count-tile").pluck("href")
      expect(hrefs).to include(dashboard_path(entraineur: trainer.id, filtre: "retard"))
    end

    # Turbo keeps the scroll on a replace visit to the same path, when the
    # page asks for it: the screen stays put instead of jumping.
    it "refreshes in place from the tiles and tabs" do
      get dashboard_path

      page = Nokogiri::HTML(response.body)
      expect(page.at_css('meta[name="turbo-refresh-scroll"]')["content"]).to eq("preserve")
      expect(page.at_css('meta[name="turbo-refresh-method"]')["content"]).to eq("morph")
      expect(page.css("a.count-tile, .tabs a.tabs__tab").map { |a| a["data-turbo-action"] }.uniq).to eq([ "replace" ])
    end

    it "ignores a trainer the viewer can't see" do
      get dashboard_path(entraineur: create(:user, :super_admin).id)

      expect(response.body).to include("Mienne Test", "Sienne Test")
    end
  end

  it "keeps an employee to their own services, whatever the params" do
    service_for(employee, client_name: "Mienne")
    other = create(:user)
    service_for(other, client_name: "Sienne")
    sign_in employee

    get dashboard_path(entraineur: other.id)

    expect(response.body).to include("Mienne Test")
    expect(response.body).not_to include("Sienne Test", "L'équipe")
  end

  it "lists 50 services a page, while the tiles count them all" do
    stub_const("DashboardsController::PER_PAGE", 2)
    3.times { |i| service_for(employee, client_name: "Client#{i}") }
    sign_in employee

    get dashboard_path(page: 2)

    expect(response.body).to include("Client2 Test")
    expect(response.body).not_to include("Client0 Test")
    expect(Nokogiri::HTML(response.body).at_css(".count-tile .count-tile__value").text).to eq("3")
  end

  describe "administration" do
    def admin_tiles
      Nokogiri::HTML(response.body).css(".count-tiles--admin .count-tile").to_h do |tile|
        [ tile.at_css(".count-tile__label").text, tile.at_css(".count-tile__value").text.to_i ]
      end
    end

    it "shows admins what waits on them this pay period" do
      create(:session, occurred_at: Time.current.change(hour: 9))
      create(:consultation, occurred_at: Time.current.change(hour: 9))
      create(:service_definition, paid_sessions: nil)
      sign_in create(:user, :admin)

      get dashboard_path

      expect(admin_tiles).to include("Séances à confirmer" => 1, "Consultations à confirmer" => 1,
                                     "Allocations à définir" => 1, "Consultations à lier" => 1)
      expect(response.body).to include(import_clients_path)
    end

    it "is left out for managers, and on one trainer's page" do
      sign_in create(:user, :manager)
      get dashboard_path
      expect(admin_tiles).to be_empty

      sign_in create(:user, :admin)
      get dashboard_path(entraineur: create(:user).id)
      expect(admin_tiles).to be_empty
    end
  end
end
