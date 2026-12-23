require "rails_helper"

RSpec.describe "Confirmations", type: :request do
  # The period 22 Nov – 5 Dec 2026 is current; 8–21 Nov is the one before.
  before { travel_to Time.zone.local(2026, 11, 26, 12, 0) }

  let(:admin) { create(:user, :admin) }
  let(:trainer) { create(:user, first_name: "Zoé", last_name: "Roy") }
  let(:turbo) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }
  let(:service) do
    create(:fliip_service, purchase_date: Date.new(2026, 10, 1), start_date: Date.new(2026, 10, 1),
                           service_definition: create(:service_definition, paid_sessions: 20, free_sessions: 0))
  end

  # A séance at a given time, past the booking rules' date window.
  def seance_at(time, **attrs)
    create(:session, fliip_service: service, user: trainer, **attrs).tap { |s| s.update_columns(occurred_at: time) }
  end

  def consultation_at(time, **attrs)
    create(:consultation, user: trainer, occurred_at: time, **attrs)
  end

  def group_at(time, size: 2)
    create(:semi_prive_group, size: size, trainer: trainer, occurred_at: time)
  end

  # The list is only visible in the markup.
  def listed(name)
    Nokogiri::HTML(response.body).css("input[name='#{name}[]']").map { |input| input["value"].to_i }
  end

  describe "GET /confirmations" do
    %i[admin super_admin].each do |role|
      it "opens for #{role == :admin ? 'an admin' : 'the super admin'}" do
        sign_in create(:user, role)
        get confirmations_path

        expect(response).to have_http_status(:ok)
      end
    end

    %i[employee manager].each do |role|
      it "sends a #{role} back with the alert" do
        sign_in(role == :employee ? create(:user) : create(:user, role))
        get confirmations_path

        expect(response).to redirect_to(authenticated_root_path)
        expect(flash[:alert]).to eq("Non autorisé·e.")
      end
    end

    it "lists the chosen period's unconfirmed séances and consultations, and none across its edges" do
      last_seance = seance_at(Time.zone.local(2026, 11, 21, 18, 0))
      first_seance = seance_at(Time.zone.local(2026, 11, 22, 9, 0))
      last_consultation = consultation_at(Time.zone.local(2026, 11, 21, 19, 0))
      first_consultation = consultation_at(Time.zone.local(2026, 11, 22, 10, 0))
      seance_at(Time.zone.local(2026, 11, 23, 9, 0), confirmed: true)
      consultation_at(Time.zone.local(2026, 11, 23, 10, 0), confirmed: true)
      sign_in admin

      get confirmations_path
      expect(listed(:session_ids)).to eq([ first_seance.id ])
      expect(listed(:consultation_ids)).to eq([ first_consultation.id ])

      get confirmations_path(periode: "2026-11-08")
      expect(listed(:session_ids)).to eq([ last_seance.id ])
      expect(listed(:consultation_ids)).to eq([ last_consultation.id ])
    end

    it "puts a trainer's séances, semi-privé groups and consultations together in date order" do
      consultation = consultation_at(Time.zone.local(2026, 11, 23, 8, 0))
      seance = seance_at(Time.zone.local(2026, 11, 24, 9, 0))
      group = group_at(Time.zone.local(2026, 11, 23, 9, 0), size: 3)
      sign_in admin

      get confirmations_path

      section = Nokogiri::HTML(response.body).at_css("#confirm_section_user_#{trainer.id}")
      expect(section.css("li").map { |li| li["id"] }).to eq(
        [ "item_consultation_#{consultation.id}", "semi_prive_group_#{group.id}_item", "item_session_#{seance.id}" ]
      )
      expect(section.at_css(".confirm-group__head").text).to include("3 à confirmer")
    end

    it "shows a semi-privé group as one row with all its clients and one checkbox" do
      group = group_at(Time.zone.local(2026, 11, 23, 9, 0), size: 3)
      sign_in admin

      get confirmations_path

      expect(listed(:semi_prive_group_ids)).to eq([ group.id ])
      expect(listed(:session_ids)).to be_empty
      row = Nokogiri::HTML(response.body).at_css("#semi_prive_group_#{group.id}_item").text.squish
      expect(row).to include(*group.sessions.map { |s| s.fliip_user.full_name }, "Semi-privé · 3 client·es")
    end

    it "brings the whole semi-privé group when the name matches one of its clients" do
      group = group_at(Time.zone.local(2026, 11, 23, 9, 0))
      group.sessions.first.fliip_user.update_columns(user_firstname: "Hélène", user_lastname: "Gagnon")
      sign_in admin

      get confirmations_path(q: "gagnon")

      row = Nokogiri::HTML(response.body).at_css("#semi_prive_group_#{group.id}_item").text.squish
      expect(row).to include(group.sessions.second.fliip_user.full_name)
    end

    it "finds a client by name without accents" do
      seance = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      seance.fliip_user.update_columns(user_firstname: "Hélène", user_lastname: "Gagnon")
      seance_at(Time.zone.local(2026, 11, 23, 10, 0), fliip_service: create(:fliip_service))
      sign_in admin

      get confirmations_path(q: "helene")

      expect(listed(:session_ids)).to eq([ seance.id ])
    end

    it "numbers each séance in its service" do
      seance_at(Time.zone.local(2026, 11, 10, 9, 0)).update_columns(confirmed: true)
      listed = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in admin

      get confirmations_path

      row = Nokogiri::HTML(response.body).at_css("#session_#{listed.id} .seance-row__number")
      expect(row.text).to eq("Séance #2")
    end

    it "shows each consultation's own duration" do
      half = consultation_at(Time.zone.local(2026, 11, 23, 8, 0), duration: 0.5)
      full = consultation_at(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in admin

      get confirmations_path(periode: "2026-11-22")

      page = Nokogiri::HTML(response.body)
      shown = [ half, full ].map { |c| page.at_css("#item_consultation_#{c.id} .seance-row__duration").text }
      expect(shown).to eq([ "30 min", "1 h" ])
    end

    it "filters séances and consultations by trainer and by name" do
      mine = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      mine.fliip_user.update_columns(user_firstname: "Hélène", user_lastname: "Gagnon")
      seance_at(Time.zone.local(2026, 11, 23, 10, 0), user: create(:user))
      prospect = consultation_at(Time.zone.local(2026, 11, 23, 11, 0), first_name: "Julie", last_name: "Gagnon")
      create(:consultation, last_name: "Gagnon", occurred_at: Time.zone.local(2026, 11, 23, 12, 0))
      consultation_at(Time.zone.local(2026, 11, 23, 13, 0), first_name: "Marc", last_name: "Roy")
      sign_in admin

      get confirmations_path(employee_id: trainer.id, q: "gagnon")

      expect(listed(:session_ids)).to eq([ mine.id ])
      expect(listed(:consultation_ids)).to eq([ prospect.id ])
    end

    it "points to the oldest earlier period that still has unconfirmed séances or consultations" do
      consultation_at(Time.zone.local(2026, 10, 30, 9, 0))
      seance_at(Time.zone.local(2026, 11, 10, 9, 0))
      sign_in admin

      get confirmations_path

      expect(response.body).to include("2 séance(s) ou consultation(s) non confirmée(s) dans des périodes précédentes")
      expect(response.body).to include(confirmations_path(periode: "2026-10-25"))
    end
  end

  describe "the old tabs" do
    it "send the consultations tab, with its filters, to the merged page" do
      get "/confirmations/consultations?periode=2026-11-08&q=marc"

      expect(response).to redirect_to("/confirmations?periode=2026-11-08&q=marc")
    end

    it "send the séances tab to the merged page" do
      get "/confirmations/seances"

      expect(response).to redirect_to("/confirmations")
    end
  end

  describe "PATCH /confirmations" do
    it "confirms a mix of séances, semi-privé groups and consultations, records who did, and keeps the period" do
      seance = seance_at(Time.zone.local(2026, 11, 10, 9, 0))
      group = group_at(Time.zone.local(2026, 11, 11, 9, 0), size: 3)
      consultation = consultation_at(Time.zone.local(2026, 11, 12, 9, 0))
      sign_in admin

      patch confirm_confirmations_path, params: { session_ids: [ seance.id ], semi_prive_group_ids: [ group.id ],
                                                  consultation_ids: [ consultation.id ], periode: "2026-11-08" }

      expect(seance.reload).to have_attributes(confirmed: true, confirmed_by: admin)
      expect(group.sessions.reload).to all(have_attributes(confirmed: true, confirmed_by: admin))
      expect(consultation.reload).to have_attributes(confirmed: true, confirmed_by: admin)
      expect(response).to redirect_to(confirmations_path(periode: "2026-11-08"))
      expect(flash[:notice]).to eq("1 séance(s), 1 semi-privé(s) et 1 consultation(s) confirmé(s).")
    end

    it "lets an admin confirm their own séances" do
      seance = create(:session, fliip_service: service, user: admin).tap { |s| s.update_columns(occurred_at: Time.zone.local(2026, 11, 23, 9, 0)) }
      sign_in admin

      patch confirm_confirmations_path, params: { session_ids: [ seance.id ] }

      expect(seance.reload).to be_confirmed
    end

    it "warns when nothing was chosen" do
      sign_in admin
      patch confirm_confirmations_path

      expect(flash[:alert]).to eq("Rien de sélectionné.")
    end

    it "warns when everything chosen is already confirmed" do
      consultation = consultation_at(Time.zone.local(2026, 11, 23, 9, 0), confirmed: true)
      sign_in admin

      patch confirm_confirmations_path, params: { consultation_ids: [ consultation.id ] }

      expect(flash[:alert]).to eq("Rien à confirmer : la sélection est déjà confirmée.")
    end

    it "refuses a manager" do
      seance = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      group = group_at(Time.zone.local(2026, 11, 23, 10, 0))
      sign_in create(:user, :manager)

      patch confirm_confirmations_path, params: { session_ids: [ seance.id ], semi_prive_group_ids: [ group.id ] }

      expect(seance.reload).not_to be_confirmed
      expect(group.sessions.reload.map(&:confirmed)).to all(be_falsey)
    end
  end

  describe "editing a séance in place from Confirmations" do
    it "gives the confirmation row back after a save" do
      seance = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in admin

      patch session_path(seance), params: { context: "confirmations", session: { note: "vu", present: "1", duration: "1.0", date: "2026-11-23", time: "09:00" } },
                                  headers: turbo

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(seance.reload.note).to eq("vu")
    end

    it "removes the row and updates the trainer's count, consultations included, after « Supprimer »" do
      seance = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      seance_at(Time.zone.local(2026, 11, 24, 9, 0))
      consultation_at(Time.zone.local(2026, 11, 24, 10, 0))
      sign_in admin

      delete session_path(seance), params: { context: "confirmations" }, headers: turbo

      expect(Session.exists?(seance.id)).to be(false)
      expect(response.body).to include(%(action="remove" target="item_session_#{seance.id}"))
      expect(response.body).to include("2 à confirmer")
    end

    it "keeps the trainer's section while a consultation is left" do
      seance = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      consultation_at(Time.zone.local(2026, 11, 24, 10, 0))
      sign_in admin

      delete session_path(seance), params: { context: "confirmations" }, headers: turbo

      expect(response.body).not_to include(%(target="confirm_section_user_#{trainer.id}"))
      expect(response.body).to include("1 à confirmer")
    end

    it "removes the trainer's section with the last row to confirm" do
      seance = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in admin

      delete session_path(seance), params: { context: "confirmations" }, headers: turbo

      expect(response.body).to include(%(target="confirm_section_user_#{trainer.id}"))
    end

    it "gives the row back on « Annuler »" do
      seance = seance_at(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in admin

      get row_session_path(seance, context: "confirmations"), headers: { "Turbo-Frame" => "session_#{seance.id}" }

      expect(response).to have_http_status(:ok)
    end
  end

  describe "editing a consultation in place from Confirmations" do
    let!(:consultation) { consultation_at(Time.zone.local(2026, 11, 23, 9, 0)) }

    it "gives the row back with its checkbox after a save" do
      sign_in admin

      patch consultation_path(consultation), params: { context: "confirmations",
                                                       consultation: { note: "vu", date: "2026-11-23", time: "09:00" } },
                                             headers: turbo

      expect(consultation.reload.note).to eq("vu")
      expect(response.body).to include(%(name="consultation_ids[]" value="#{consultation.id}" form="confirm_form"))
    end

    it "gives the row back on « Annuler »" do
      sign_in admin

      get row_consultation_path(consultation, context: "confirmations"), headers: { "Turbo-Frame" => "consultation_#{consultation.id}" }

      expect(response.body).to include(%(name="consultation_ids[]" value="#{consultation.id}"))
    end

    it "removes the row and updates the trainer's count after « Supprimer »" do
      group_at(Time.zone.local(2026, 11, 24, 9, 0), size: 3)
      sign_in admin

      delete consultation_path(consultation), params: { context: "confirmations" }, headers: turbo

      expect(Consultation.exists?(consultation.id)).to be(false)
      expect(response.body).to include(%(action="remove" target="item_consultation_#{consultation.id}"))
      expect(response.body).to include("1 à confirmer")
    end

    it "removes the trainer's section with the last row to confirm" do
      sign_in admin

      delete consultation_path(consultation), params: { context: "confirmations" }, headers: turbo

      expect(response.body).to include(%(target="confirm_section_user_#{trainer.id}"))
    end
  end
end
