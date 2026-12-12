require "rails_helper"

RSpec.describe "Sessions", type: :request do
  let(:employee) { create(:user) }
  let(:service)  { create(:fliip_service) }

  def session_params(**overrides)
    {
      session: {
        fliip_user_id: service.fliip_user_id,
        fliip_service_id: service.id,
        date: Date.current.iso8601,
        time: "10:00",
        present: "1"
      }.merge(overrides)
    }
  end

  describe "POST /sessions" do
    it "creates a paid session for the signed-in employee" do
      sign_in employee

      expect { post sessions_path, params: session_params }.to change(Session, :count).by(1)

      session = Session.last
      expect(session.user).to eq(employee)
      expect(session.created_by).to eq(employee)
      expect(session).to be_paid
      expect(session).not_to be_confirmed
      expect(response).to redirect_to(new_seance_path)
      expect(flash[:notice]).to eq("Séance enregistrée.")

      # The blank form that follows lists the new séance among the trainer's latest.
      follow_redirect!
      expect(Nokogiri::HTML(response.body).css("#recent_sessions .seance-row").size).to eq(1)
    end

    it "records a present 30 min séance as a paid half" do
      sign_in employee
      post sessions_path, params: session_params(present: "1", duration: "0.5")

      expect(Session.last).to have_attributes(duration: 0.5, session_type: "paid")
    end

    it "uses an absence when the client was absent and one is left" do
      sign_in employee
      post sessions_path, params: session_params(present: "0", duration: "1.0")

      expect(Session.last).to have_attributes(present: false, session_type: "free")
    end

    it "records -24h (paid) when the client was absent with no absence left" do
      create(:service_usage_adjustment, fliip_service: service, kind: :free_used, amount: 2)
      sign_in employee
      post sessions_path, params: session_params(present: "0")

      expect(Session.last).to have_attributes(present: false, session_type: "paid")
    end

    it "refuses a séance when the service has no séances left" do
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 10)
      sign_in employee

      expect { post sessions_path, params: session_params }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
      # The quota error shows above the form, only visible in the markup.
      expect(response.body).to include("Aucune séance payante disponible pour ce service.")
    end

    it "refuses a duration other than 1 h or 30 min" do
      sign_in employee

      expect { post sessions_path, params: session_params(duration: "2.0") }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "shows the -24h warning when re-rendering an absent séance with no absence left" do
      create(:service_usage_adjustment, fliip_service: service, kind: :free_used, amount: 2)
      sign_in employee
      post sessions_path, params: session_params(present: "0", date: "")

      expect(response).to have_http_status(:unprocessable_content)
      warning = Nokogiri::HTML(response.body).at_css(".alert--moins24[role=alert]")
      expect(warning).to be_present
      expect(warning["hidden"]).to be_nil
    end

    it "ignores user_id from employees" do
      other = create(:user)
      sign_in employee
      post sessions_path, params: session_params(user_id: other.id)

      expect(Session.last.user).to eq(employee)
    end

    it "lets admins book for another employee" do
      sign_in create(:user, :admin)
      post sessions_path, params: session_params(user_id: employee.id)

      expect(Session.last.user).to eq(employee)
    end

    it "re-renders the form with an error when the service is cancelled" do
      service.update!(purchase_status: "C")
      sign_in employee

      expect { post sessions_path, params: session_params }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "refuses a service whose allocation is « à définir » and tells an employee to contact an admin" do
      service.service_definition.update_columns(paid_sessions: nil, free_sessions: nil)
      sign_in employee

      expect { post sessions_path, params: session_params }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("est à définir. Contactez un administrateur.")
    end

    it "refuses a service whose allocation has no pay category and tells a manager to contact an admin" do
      service.service_definition.update_columns(pay_category: nil)
      sign_in create(:user, :manager)

      expect { post sessions_path, params: session_params(user_id: employee.id) }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("est à définir. Contactez un administrateur.")
    end

    it "gives an admin the plain « à définir » refusal" do
      service.service_definition.update_columns(pay_category: nil)
      sign_in create(:user, :admin)

      expect { post sessions_path, params: session_params(user_id: employee.id) }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("est à définir.")
      expect(response.body).not_to include("Contactez un administrateur")
    end

    it "re-renders the form with an error when the service is missing from Fliip" do
      service.update!(missing_from_fliip_at: 1.day.ago)
      sign_in employee

      expect { post sessions_path, params: session_params }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "POST /sessions with a semi-privé service" do
    let(:semi_prive) { create(:service_definition, :semi_prive, paid_sessions: 10, free_sessions: 1) }
    let(:services)   { create_list(:fliip_service, 3, service_definition: semi_prive) }

    def group_params(members, **overrides)
      first = services.first
      {
        session: { fliip_user_id: first.fliip_user_id, fliip_service_id: first.id, date: Date.current.iso8601,
                   time: "10:00", present: "1", duration: "0.5", note: "Groupe" }.merge(overrides),
        semi_prive: { members: members.each_with_index.to_h { |service, i| [ (i + 1).to_s, { fliip_user_id: service.fliip_user_id, fliip_service_id: service.id } ] } }
      }
    end

    before do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in employee
    end

    it "saves one semi-privé group with a séance per client, sharing time, duration and presence" do
      expect { post sessions_path, params: group_params(services.drop(1)) }.to change(Session, :count).by(3)

      group = SemiPriveGroup.last
      expect(group.sessions.map(&:fliip_service_id)).to match_array(services.map(&:id))
      expect(group.sessions.map { |s| [ s.user_id, s.occurred_at, s.duration, s.present ] }.uniq)
        .to eq([ [ employee.id, Time.zone.local(Date.current.year, Date.current.month, Date.current.day, 10, 0), 0.5, true ] ])
      expect(response).to redirect_to(new_seance_path)
      expect(flash[:notice]).to eq("Semi-privé enregistré : 3 séances.")
    end

    it "chooses each séance's outcome from its own service when the group is absent" do
      create(:service_usage_adjustment, fliip_service: services.second, kind: :free_used, amount: 1)

      post sessions_path, params: group_params(services.drop(1).first(1), present: "0", duration: "1.0")

      expect(SemiPriveGroup.last.sessions.to_h { |s| [ s.fliip_service_id, s.outcome ] })
        .to eq(services.first.id => :absence, services.second.id => :moins24)
    end

    it "refuses a semi-privé service booked alone" do
      expect { post sessions_path, params: group_params([]) }.not_to change(Session, :count)

      expect(response).to have_http_status(:unprocessable_content)
      # Group errors sit at the top of the client block.
      expect(Nokogiri::HTML(response.body).at_css("section.client-group > .flash").text).to include(SemiPriveGroup::SIZE_MESSAGE)
    end

    it "saves nothing when one client's séance fails, and shows the error on that client's row" do
      create(:service_usage_adjustment, fliip_service: services.third, kind: :paid_used, amount: 10)

      expect { post sessions_path, params: group_params(services.drop(1)) }.not_to change(Session, :count)

      expect(response).to have_http_status(:unprocessable_content)
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("turbo-frame#semi_prive_member_2 .flash").text).to include("Aucune séance payante disponible pour ce service.")
      expect(page.at_css("turbo-frame#semi_prive_member_1 .flash")).to be_nil
      # The rows come back with their clients chosen.
      expect(page.at_css("input[name='semi_prive[members][2][fliip_user_id]']")["value"]).to eq(services.third.fliip_user_id.to_s)
    end

    it "shows the first client's error in their own block" do
      create(:service_usage_adjustment, fliip_service: services.first, kind: :paid_used, amount: 10)

      post sessions_path, params: group_params(services.drop(1))

      page = Nokogiri::HTML(response.body)
      expect(page.at_css(".client-group__member .flash").text).to include("Aucune séance payante disponible pour ce service.")
      expect(page.at_css("section.client-group > .flash")).to be_nil
    end

    it "lists every client with their service and outcome in the Récapitulatif when the save fails" do
      create(:service_usage_adjustment, fliip_service: services.second, kind: :free_used, amount: 1)
      services.third.update!(missing_from_fliip_at: 1.day.ago)

      post sessions_path, params: group_params(services.drop(1), present: "0", duration: "1.0")

      expect(response).to have_http_status(:unprocessable_content)
      lines = Nokogiri::HTML(response.body).css(".ticket-clients li.ticket-client").map { |li| li["data-dialog-line"] }
      names = services.map { |s| s.fliip_user.full_name }
      expect(lines).to eq([
        "#{names[0]} · #{services[0].service_name} · Absence",
        "#{names[1]} · #{services[1].service_name} · -24h",
        "#{names[2]} · #{services[2].service_name} · Absence"
      ])
    end
  end

  describe "POST /sessions with a semi-privé service, timesheet switch off" do
    let(:services) { create_list(:fliip_service, 2, service_definition: create(:service_definition, :semi_prive)) }

    def single_params(service, members: [])
      {
        session: { fliip_user_id: service.fliip_user_id, fliip_service_id: service.id, date: Date.current.iso8601, time: "10:00", present: "1" },
        semi_prive: { members: members.each_with_index.to_h { |m, i| [ (i + 1).to_s, { fliip_user_id: m.fliip_user_id, fliip_service_id: m.id } ] } }
      }
    end

    it "saves a single séance for an employee, outside any group, as before" do
      sign_in employee

      expect { post sessions_path, params: single_params(services.first, members: [ services.second ]) }.to change(Session, :count).by(1)

      expect(Session.last).to have_attributes(fliip_service_id: services.first.id, semi_prive_group_id: nil)
      expect(SemiPriveGroup.count).to eq(0)
      expect(flash[:notice]).to eq("Séance enregistrée.")
    end

    it "still asks an admin for a group" do
      sign_in create(:user, :admin)

      expect { post sessions_path, params: single_params(services.first) }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)

      expect { post sessions_path, params: single_params(services.first, members: [ services.second ]) }.to change(SemiPriveGroup, :count).by(1)
    end
  end

  describe "PATCH /sessions/:id and DELETE /sessions/:id" do
    let!(:session_record) { create(:session, fliip_service: service, user: employee, note: "original") }

    it "lets the owner update their unconfirmed session" do
      sign_in employee
      patch session_path(session_record),
            params: { session: { note: "updated", present: "1",
                                 date: Date.current.iso8601, time: "11:00" } },
            headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

      expect(response).to have_http_status(:ok)
      expect(session_record.reload.note).to eq("updated")
    end

    it "refuses updates from another employee" do
      sign_in create(:user)
      patch session_path(session_record), params: { session: { note: "hacked" } }

      expect(session_record.reload.note).to eq("original")
    end

    it "refuses deletes from another employee" do
      sign_in create(:user)

      expect { delete session_path(session_record) }.not_to change(Session, :count)
    end

    it "keeps a deactivated owner selected in the admin edit card" do
      employee.update!(active: false)
      sign_in create(:user, :admin)

      get edit_session_path(session_record), headers: { "Turbo-Frame" => "session_#{session_record.id}" }

      # The selected option is only visible in the markup.
      expect(Nokogiri::HTML(response.body).at_css("select[name='session[user_id]'] option[selected]")["value"]).to eq(employee.id.to_s)
    end

    it "lets admins delete confirmed sessions" do
      session_record.update_columns(confirmed: true)
      sign_in create(:user, :admin)

      expect { delete session_path(session_record) }.to change(Session, :count).by(-1)
    end
  end

  context "when signed out" do
    it "redirects every sessions route to sign-in" do
      session_record = create(:session)

      post sessions_path, params: session_params
      expect(response).to redirect_to(new_user_session_path)
      get edit_session_path(session_record)
      expect(response).to redirect_to(new_user_session_path)
      get row_session_path(session_record)
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "choosing the trainer on create" do
    let(:super_admin) { create(:user, :super_admin) }

    it "ignores user_id from managers" do
      manager = create(:user, :manager)
      sign_in manager
      post sessions_path, params: session_params(user_id: employee.id)

      expect(Session.last.user).to eq(manager)
    end

    it "books for the admin when they leave the trainer blank" do
      admin = create(:user, :admin)
      sign_in admin
      post sessions_path, params: session_params

      expect(Session.last.user).to eq(admin)
      expect(Session.last.created_by).to eq(admin)
    end

    it "never books a session for the super admin" do
      sign_in create(:user, :admin)

      expect { post sessions_path, params: session_params(user_id: super_admin.id) }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "requires the super admin to choose a trainer" do
      sign_in super_admin

      expect { post sessions_path, params: session_params }.not_to change(Session, :count)
      expect(response).to have_http_status(:unprocessable_content)
      # The error shows above the form, only visible in the markup.
      expect(response.body).to include("Veuillez choisir un·e employé·e.")

      post sessions_path, params: session_params(user_id: employee.id)
      expect(Session.last.user).to eq(employee)
      expect(Session.last.created_by).to eq(super_admin)
    end
  end

  describe "editing by role" do
    let(:manager)  { create(:user, :manager) }
    let(:own)      { create(:session, fliip_service: service, user: employee, note: "original", occurred_at: 1.day.ago.change(hour: 10, min: 0)) }
    let(:confirmed) do
      create(:session, fliip_service: service, user: employee, occurred_at: 2.days.ago.change(min: 0)).tap do |s|
        s.update_columns(confirmed: true)
      end
    end
    let(:managers_own) { create(:session, fliip_service: service, user: manager, occurred_at: 3.days.ago.change(min: 0)) }

    def update_params(**overrides)
      { session: { note: "updated", present: "1", date: Date.current.iso8601, time: "15:00" }.merge(overrides) }
    end

    it "lets employees open their own unconfirmed session but not a confirmed one" do
      sign_in employee

      get edit_session_path(own)
      expect(response).to have_http_status(:ok)

      get edit_session_path(confirmed)
      expect(response).to redirect_to(session_confirmations_path)
      expect(flash[:alert]).to eq("Non autorisé·e.")
    end

    it "answers 403 to JSON requests it refuses" do
      sign_in employee

      delete session_path(confirmed), headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:forbidden)
      expect(confirmed.reload).to be_present
    end

    it "ignores a trainer change from the owner" do
      sign_in employee
      patch session_path(own), params: update_params(user_id: create(:user).id)

      expect(own.reload.note).to eq("updated")
      expect(own.user).to eq(employee)
    end

    it "lets managers edit only their own sessions" do
      sign_in manager

      patch session_path(managers_own), params: update_params
      expect(managers_own.reload.note).to eq("updated")

      patch session_path(own), params: update_params(note: "manager", time: "16:00")
      expect(own.reload.note).to eq("original")
    end

    it "lets admins edit a confirmed session and reassign it" do
      other = create(:user)
      sign_in create(:user, :admin)

      patch session_path(confirmed), params: update_params(user_id: other.id), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

      expect(response).to have_http_status(:ok)
      expect(confirmed.reload.user).to eq(other)
    end

    it "refuses to reassign a session to the super admin" do
      super_admin = create(:user, :super_admin)
      sign_in create(:user, :admin)

      patch session_path(own), params: update_params(user_id: super_admin.id), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(own.reload.user).to eq(employee)
    end

    it "lets the super admin edit and delete any session" do
      confirmed
      sign_in create(:user, :super_admin)

      patch session_path(managers_own), params: update_params(note: "super")
      expect(managers_own.reload.note).to eq("super")
      expect { delete session_path(confirmed) }.to change(Session, :count).by(-1)
    end

    it "leaves the super admin out of the admin's trainer list" do
      super_admin = create(:user, :super_admin)
      sign_in create(:user, :admin)

      get edit_session_path(own), headers: { "Turbo-Frame" => "session_#{own.id}" }

      # The option list is only visible in the markup.
      values = Nokogiri::HTML(response.body).css("select[name='session[user_id]'] option").map { |o| o["value"] }
      expect(values).to include(employee.id.to_s)
      expect(values).not_to include(super_admin.id.to_s)
    end
  end

  describe "editing in place (Service page and Saisir)" do
    let(:stream) { { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" } }
    let(:service) { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 2, free_sessions: 1)) }
    let!(:own) { create(:session, fliip_service: service, user: employee, note: "original", occurred_at: 1.day.ago.change(hour: 10, min: 0)) }

    def update_params(**overrides)
      { session: { note: "updated", present: "1", duration: "1.0", date: 1.day.ago.to_date.iso8601, time: "10:00" }.merge(overrides) }
    end

    it "opens the edit card in the séance's frame" do
      sign_in employee
      get edit_session_path(own), headers: { "Turbo-Frame" => "session_#{own.id}" }

      expect(response).to have_http_status(:ok)
    end

    it "gives the card back on « Annuler », for both lists" do
      sign_in employee
      get row_session_path(own), headers: { "Turbo-Frame" => "session_#{own.id}" }
      expect(response).to have_http_status(:ok)

      get row_session_path(own, context: "saisir"), headers: { "Turbo-Frame" => "session_#{own.id}" }
      expect(response).to have_http_status(:ok)
    end

    it "gives Séances récentes its numbered row back after a save" do
      sign_in create(:user, :admin)
      patch session_path(own), params: update_params.merge(context: "recentes"), headers: stream

      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      row = Nokogiri::HTML(response.body.match(%r{<template>(.*)</template>}m)[1])
      expect(row.at_css(".seance-row--recentes .seance-row__number").text).to eq("Séance #1")
      expect(row.at_css(".seance-row__note").text).to include("updated")
    end

    it "takes the row out of Séances récentes after a delete" do
      sign_in create(:user, :admin)
      delete session_path(own), params: { context: "recentes" }, headers: stream

      expect(Session.exists?(own.id)).to be(false)
      expect(response.body).to include(%(action="remove" target="item_session_#{own.id}"))
    end

    it "lets the owner update an unconfirmed séance, answering with streams" do
      sign_in employee
      patch session_path(own), params: update_params, headers: stream

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(own.reload.note).to eq("updated")
    end

    it "answers Saisir's edits with streams too" do
      sign_in employee
      patch session_path(own), params: update_params.merge(context: "saisir", trainer_id: employee.id), headers: stream

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    end

    it "refuses the owner once the séance is confirmed" do
      own.update_columns(confirmed: true)
      sign_in employee
      patch session_path(own), params: update_params, headers: stream

      expect(response).to have_http_status(:forbidden)
      expect(own.reload.note).to eq("original")
    end

    it "refuses another employee" do
      sign_in create(:user)
      patch session_path(own), params: update_params, headers: stream

      expect(response).to have_http_status(:forbidden)
      expect(own.reload.note).to eq("original")
    end

    it "lets an admin update a confirmed séance" do
      own.update_columns(confirmed: true)
      sign_in create(:user, :admin)
      patch session_path(own), params: update_params, headers: stream

      expect(response).to have_http_status(:ok)
      expect(own.reload.note).to eq("updated")
    end

    it "makes the séance an absence when presence changes and one is left" do
      sign_in employee
      patch session_path(own), params: update_params(present: "0"), headers: stream

      expect(own.reload).to be_free
    end

    it "refuses an edit that needs a séance the service doesn't have" do
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 1.5)
      own.update_columns(duration: 0.5)
      sign_in employee
      patch session_path(own), params: update_params(duration: "1.0"), headers: stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(own.reload.duration).to eq(0.5)
    end

    it "deletes with streams" do
      sign_in employee

      expect { delete session_path(own), headers: stream }.to change(Session, :count).by(-1)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    end
  end

  describe "routes open to every signed-in user" do
    let(:session_record) { create(:session, fliip_service: service) }

    %i[employee manager admin super_admin].each do |role|
      it "serves the row to a #{role}" do
        sign_in(role == :employee ? create(:user) : create(:user, role))

        get row_session_path(session_record)
        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe "POST /refresh_clients" do
    let(:new_clients) { instance_double(FliipApi::NewClients) }

    before do
      allow(FliipApi::Client).to receive(:new).and_return(instance_double(FliipApi::Client))
      allow(FliipApi::NewClients).to receive(:new).and_return(new_clients)
      sign_in employee
    end

    it "imports new clients from Fliip for any signed-in user" do
      allow(new_clients).to receive(:call).and_return(FliipApi::BatchSync::Summary.new(2, 2, [], []))

      post refresh_clients_path

      expect(new_clients).to have_received(:call)
      expect(response).to redirect_to(new_seance_path)
      expect(flash[:notice]).to eq("2 client·e(s) ajouté·e(s) depuis Fliip.")
    end

    it "says when there is nobody new" do
      allow(new_clients).to receive(:call).and_return(FliipApi::BatchSync::Summary.empty)

      post refresh_clients_path

      expect(flash[:notice]).to eq("Aucun·e nouveau·elle client·e dans Fliip.")
    end

    it "mentions clients that failed to import" do
      allow(new_clients).to receive(:call).and_return(FliipApi::BatchSync::Summary.new(1, 1, [], [ "9: boom" ]))

      post refresh_clients_path

      expect(flash[:notice]).to eq("1 client·e(s) ajouté·e(s) depuis Fliip. 1 en échec, réessayez plus tard.")
    end

    it "shows a French message, not the raw error, when Fliip is unavailable" do
      allow(new_clients).to receive(:call).and_raise(FliipApi::Unavailable, "/users/get: HTTP 503")

      post refresh_clients_path

      expect(response).to redirect_to(new_seance_path)
      expect(flash[:alert]).to eq("Fliip ne répond pas, réessayez plus tard.")
    end
  end
end
