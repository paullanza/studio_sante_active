require "rails_helper"

RSpec.describe "Bookings", type: :request do
  describe "GET /seances/new" do
    it "redirects to sign-in when signed out" do
      get new_seance_path

      expect(response).to redirect_to(new_user_session_path)
    end

    %i[employee manager admin super_admin].each do |role|
      it "opens the booking page for a #{role}" do
        sign_in(role == :employee ? create(:user) : create(:user, role))

        get new_seance_path

        expect(response).to have_http_status(:ok)
      end
    end

    context "with a client whose service's allocation is « à définir »" do
      let(:client) { create(:fliip_user) }

      before { create(:fliip_service, fliip_user: client, service_definition: create(:service_definition, pay_category: nil)) }

      def reasons
        Nokogiri::HTML(response.body).css(".service-option--blocked .service-option__reason").map(&:text)
      end

      it "tells a manager to contact an admin" do
        sign_in create(:user, :manager)
        get new_seance_path(fliip_user_id: client.id)

        expect(reasons).to eq([ "Allocation à définir : contactez un administrateur" ])
      end

      it "gives an admin the plain reason" do
        sign_in create(:user, :admin)
        get new_seance_path(fliip_user_id: client.id)

        expect(reasons).to eq([ "Allocation à définir" ])
      end
    end

    context "with a client chosen" do
      let(:client) { create(:fliip_user) }

      before { sign_in create(:user) }

      def service_radio(service)
        Nokogiri::HTML(response.body).at_css("input[type=radio][name='session[fliip_service_id]'][value='#{service.id}']")
      end

      it "lists the client's services and checks the only bookable one" do
        bookable = create(:fliip_service, fliip_user: client, service_name: "Ent. privé, 12 mois")
        used_up = create(:fliip_service, fliip_user: client, service_name: "Ent. privé, 3 mois")
        create(:service_usage_adjustment, fliip_service: used_up, kind: :paid_used, amount: 10)

        get new_seance_path(fliip_user_id: client.id)

        expect(response).to have_http_status(:ok)
        expect(service_radio(bookable)["checked"]).to eq("checked")
        # A fully used service shows its reason and has no radio to choose it.
        expect(service_radio(used_up)).to be_nil
        expect(response.body).to include("Ent. privé, 3 mois", "Toutes les séances utilisées")
      end

      it "shows an allocation « à définir » as not bookable, and books a 0/0 one by the quota rules" do
        to_define = create(:fliip_service, fliip_user: client, service_name: "Nouveau service",
                           service_definition: create(:service_definition, paid_sessions: nil, free_sessions: nil))
        zero = create(:fliip_service, fliip_user: client, service_name: "Zéro",
                      service_definition: create(:service_definition, paid_sessions: 0, free_sessions: 0))

        get new_seance_path(fliip_user_id: client.id)

        expect(service_radio(to_define)).to be_nil
        expect(service_radio(zero)).to be_nil
        reasons = Nokogiri::HTML(response.body).css(".service-option--blocked .service-option__reason").map(&:text)
        expect(reasons).to contain_exactly("Allocation à définir : contactez un administrateur", "Toutes les séances utilisées")
      end

      it "offers « 1 h 30 » alone for a 90-minute service, « 1 h » and « 30 min » otherwise" do
        ninety = create(:fliip_service, fliip_user: client, service_definition: create(:service_definition, :ninety_minutes))
        other = create(:fliip_service, fliip_user: client)

        get new_seance_path(fliip_user_id: client.id, fliip_service_id: ninety.id)

        page = Nokogiri::HTML(response.body)
        shown = page.css(".segmented__option:not([hidden]) input[name='session[duration]']")
        expect(shown.map { |input| [ input["value"], input["checked"] ] }).to eq([ [ "1.5", "checked" ] ])
        expect(page.css(".segmented__option[hidden] input[name='session[duration]']").map { |input| input["disabled"] }).to eq(%w[disabled disabled])
        # The service radios say which services are 90-minute ones (seance_duration_controller.js).
        expect(service_radio(ninety)["data-ninety-minutes"]).to eq("true")
        expect(service_radio(other)["data-ninety-minutes"]).to eq("false")

        get new_seance_path(fliip_user_id: client.id, fliip_service_id: other.id)

        shown = Nokogiri::HTML(response.body).css(".segmented__option:not([hidden]) input[name='session[duration]']")
        expect(shown.map { |input| input["value"] }).to eq(%w[1.0 0.5])
      end

      it "preselects the service from fliip_service_id" do
        create(:fliip_service, fliip_user: client)
        wanted = create(:fliip_service, fliip_user: client)

        get new_seance_path(fliip_user_id: client.id, fliip_service_id: wanted.id)

        expect(service_radio(wanted)["checked"]).to eq("checked")
      end

      it "checks nothing when several services can be booked" do
        services = create_list(:fliip_service, 2, fliip_user: client)

        get new_seance_path(fliip_user_id: client.id)

        expect(services.map { |s| service_radio(s)["checked"] }).to all(be_nil)
      end

      it "opens the consultation tab" do
        get new_seance_path(fliip_user_id: client.id, tab: "consultation")

        expect(response).to have_http_status(:ok)
        expect(Nokogiri::HTML(response.body).at_css("form[action='#{consultations_path}']")).to be_present
      end
    end

    it "shows whether a consultation is confirmed to admins only" do
      status = -> { Nokogiri::HTML(response.body).css(".consultation-card .seance-card__status").map { |s| s.text.strip } }
      { employee: [], manager: [], admin: [ "Non confirmée" ] }.each do |role, expected|
        user = user_for(role)
        create(:consultation, user: user)
        sign_in user

        get new_seance_path(tab: "consultation")

        expect(Nokogiri::HTML(response.body).css(".consultation-card").size).to eq(1)
        expect(status.call).to eq(expected)
      end
    end

    describe "the side list of latest séances" do
      let(:trainer) { create(:user) }
      let(:other)   { create(:user) }
      let(:service) { create(:fliip_service) }

      before do
        create(:session, fliip_service: service, user: trainer, occurred_at: 2.days.ago.change(min: 0))
        create(:session, fliip_service: service, user: other, occurred_at: 1.day.ago.change(min: 0))
      end

      def listed_trainer_sessions
        Nokogiri::HTML(response.body).css("#recent_sessions .seance-row").size
      end

      it "shows the signed-in trainer's séances, never the client's" do
        sign_in trainer

        get new_seance_path(fliip_user_id: service.fliip_user_id)

        expect(listed_trainer_sessions).to eq(1)
        expect(response.body).to include("Mes 10 dernières séances")
      end

      it "shows the trainer an admin picked" do
        sign_in create(:user, :admin)

        get new_seance_path(fliip_user_id: service.fliip_user_id, trainer_id: other.id)

        expect(listed_trainer_sessions).to eq(1)
        expect(Nokogiri::HTML(response.body).at_css("#session_user_id option[selected]")["value"]).to eq(other.id.to_s)
      end

      it "ignores trainer_id from an employee" do
        sign_in create(:user)

        get new_seance_path(fliip_user_id: service.fliip_user_id, trainer_id: other.id)

        expect(listed_trainer_sessions).to eq(0)
      end

      it "shows each séance's service usage, as on the Service page" do
        create(:session, fliip_service: service, user: trainer, present: false, occurred_at: 3.days.ago.change(min: 0))
        sign_in trainer

        get new_seance_path

        usage = Nokogiri::HTML(response.body).at_css("#recent_sessions .seance-row__counts").text.squish
        # Counts the whole service, other trainers included.
        expect(usage).to eq("2 / 10 · abs. 1 / 2")
      end

      it "counts the usage in the same number of queries for 2 or 6 services" do
        sign_in trainer
        count_queries = lambda do
          queries = 0
          counter = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get new_seance_path }
          queries
        end

        create(:session, user: trainer, occurred_at: 3.days.ago.change(min: 0))
        get new_seance_path # the first request loads a few things once
        with_two = count_queries.call
        4.times { |n| create(:session, user: trainer, occurred_at: (4 + n).days.ago.change(min: 0)) }

        expect(count_queries.call).to eq(with_two)
      end
    end

    it "offers admins every selectable employee but never the super admin" do
      employee    = create(:user)
      super_admin = create(:user, :super_admin)
      sign_in create(:user, :admin)

      get new_seance_path(fliip_user_id: create(:fliip_service).fliip_user_id)

      # The trainer options are only visible in the markup.
      expect(response.body).to include(%(<option value="#{employee.id}"))
      expect(response.body).not_to include(%(<option value="#{super_admin.id}"))
    end

    it "asks the super admin to pick an employee instead of booking for themself" do
      create(:user)
      sign_in create(:user, :super_admin)

      get new_seance_path(fliip_user_id: create(:fliip_service).fliip_user_id)

      # The required select and its prompt are only visible in the markup.
      expect(response.body).to include("Choisir un·e employé·e")
      expect(response.body).not_to include("Moi (")
    end
  end

  describe "semi-privé" do
    let(:semi_prive) { create(:service_definition, :semi_prive) }
    let(:client)     { create(:fliip_user) }
    let!(:semi_prive_service) { create(:fliip_service, fliip_user: client, service_definition: semi_prive, service_name: "Ent. semi-privé") }

    before do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in create(:user)
    end

    it "opens the other clients' rows when the chosen service is semi-privé" do
      get new_seance_path(fliip_user_id: client.id, fliip_service_id: semi_prive_service.id)

      section = Nokogiri::HTML(response.body).at_css("fieldset.semi-prive")
      expect(section["hidden"]).to be_nil
      expect(section.css("turbo-frame#semi_prive_member_1")).to be_present
    end

    it "stacks the other clients' rows in the client block, right under the first client and their services" do
      get new_seance_path(fliip_user_id: client.id, fliip_service_id: semi_prive_service.id)

      block = Nokogiri::HTML(response.body).at_css("section.client-group")
      expect(block.children.css(".client-group__member, fieldset.semi-prive").map { |el| el.name }.first(2)).to eq(%w[div fieldset])
      expect(block.at_css(".client-group__member .chosen-client")["data-client-name"]).to eq(client.full_name)
      expect(block.at_css("fieldset.semi-prive button.semi-prive__add")).to be_present
    end

    it "lists the first client with their service and outcome in the Récapitulatif" do
      get new_seance_path(fliip_user_id: client.id, fliip_service_id: semi_prive_service.id)

      page = Nokogiri::HTML(response.body)
      lines = page.css(".ticket-clients li.ticket-client").map { |li| li["data-dialog-line"] }
      expect(lines).to eq([ "#{client.full_name} · Ent. semi-privé · Présent·e" ])
      expect(page.at_css("button[form=seance_form]").text).to include("Enregistrer le semi-privé")
    end

    it "gives each client of the semi-privé their own note, and turns the séance's note off" do
      get new_seance_path(fliip_user_id: client.id, fliip_service_id: semi_prive_service.id)

      page = Nokogiri::HTML(response.body)
      first_note = page.at_css(".client-group__member fieldset.semi-prive__first-note")
      expect(first_note["hidden"]).to be_nil
      expect(first_note.at_css("textarea[name='semi_prive[first_note]']")).to be_present
      expect(page.at_css("fieldset.semi-prive__shared-note")["disabled"]).not_to be_nil
    end

    it "keeps the séance's own note for another service" do
      private_service = create(:fliip_service, fliip_user: client)

      get new_seance_path(fliip_user_id: client.id, fliip_service_id: private_service.id)

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("fieldset.semi-prive__shared-note")["disabled"]).to be_nil
      expect(page.at_css("fieldset.semi-prive__first-note")["disabled"]).not_to be_nil
    end

    it "keeps the rows closed for another service" do
      private_service = create(:fliip_service, fliip_user: client)

      get new_seance_path(fliip_user_id: client.id, fliip_service_id: private_service.id)

      expect(Nokogiri::HTML(response.body).at_css("fieldset.semi-prive")["hidden"]).not_to be_nil
    end

    describe "GET /seances/semi-prive/client" do
      it "offers a client search in an empty row" do
        get semi_prive_member_path(index: 2)

        frame = Nokogiri::HTML(response.body).at_css("turbo-frame#semi_prive_member_2")
        expect(frame.css("input[type=search]")).to be_present
      end

      it "lists only the chosen client's semi-privé services" do
        create(:fliip_service, fliip_user: client, service_name: "Ent. privé")

        get semi_prive_member_path(index: 1, fliip_user_id: client.id)

        frame = Nokogiri::HTML(response.body).at_css("turbo-frame#semi_prive_member_1")
        expect(frame.at_css("input[name='semi_prive[members][1][fliip_user_id]']")["value"]).to eq(client.id.to_s)
        radios = frame.css("input[name='semi_prive[members][1][fliip_service_id]']")
        expect(radios.map { |r| r["value"] }).to eq([ semi_prive_service.id.to_s ])
        expect(radios.first["checked"]).to eq("checked")
        expect(frame.at_css("textarea[name='semi_prive[members][1][note]']")).to be_present
      end
    end
  end

  describe "semi-privé with the timesheet switch off" do
    let(:client) { create(:fliip_user) }
    let!(:semi_prive_service) { create(:fliip_service, fliip_user: client, service_definition: create(:service_definition, :semi_prive)) }

    it "books a semi-privé service as a single séance for an employee: no group block" do
      sign_in create(:user)

      get new_seance_path(fliip_user_id: client.id, fliip_service_id: semi_prive_service.id)

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("fieldset.semi-prive")).to be_nil
      expect(page.at_css(".ticket__group")).to be_nil
      expect(page.at_css("#session_fliip_service_id_#{semi_prive_service.id}")["data-semi-prive"]).to eq("false")
    end

    it "keeps the group for an admin" do
      sign_in create(:user, :admin)

      get new_seance_path(fliip_user_id: client.id, fliip_service_id: semi_prive_service.id)

      expect(Nokogiri::HTML(response.body).at_css("fieldset.semi-prive")["hidden"]).to be_nil
    end
  end
end
