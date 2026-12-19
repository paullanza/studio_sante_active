require "rails_helper"

RSpec.describe "Role-based access", type: :request do
  let(:employee)    { create(:user) }
  let(:manager)     { create(:user, :manager) }
  let(:admin)       { create(:user, :admin) }
  let(:super_admin) { create(:user, :super_admin) }

  describe "after sign-in" do
    def sign_in_with_form(user)
      post user_session_path, params: { user: { email: user.email, password: "password123" } }
    end

    it "sends every role to the dashboard" do
      [ employee, manager, admin, super_admin ].each do |user|
        reset!
        sign_in_with_form(user)
        expect(response).to redirect_to(dashboard_path), user.role
      end
    end

    it "refuses deactivated users" do
      user = create(:user, :inactive)
      sign_in_with_form(user)
      expect(response).not_to redirect_to(user_path(user))

      get user_path(user)
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "the site root" do
    it "shows the dashboard to every role" do
      [ employee, manager, admin, super_admin ].each do |user|
        sign_in user
        get authenticated_root_path
        expect(response).to have_http_status(:ok), user.role
      end
    end

    it "shows sign-in when signed out" do
      get "/"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(user_session_path)
    end
  end

  describe "a user deactivated mid-session" do
    it "is signed out on the next request" do
      sign_in employee
      employee.update!(active: false)

      get user_path(employee)
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  # Sign-up is the only Devise registration route (see registrations_spec.rb).
  describe "sign-up" do
    it "is open to signed-out visitors" do
      get new_user_registration_path
      expect(response).to have_http_status(:ok)
    end

    it "sends a signed-in user to the dashboard" do
      sign_in employee
      get new_user_registration_path
      expect(response).to redirect_to(dashboard_path)
    end
  end


  # One row per route in the Pundit Authorization Spec's permission matrix:
  # the request to make, and the roles allowed to make it. Every role not
  # listed must be refused. Detailed rules live in each controller's spec.
  describe "route permission matrix" do
    ROLES = %i[employee manager admin super_admin].freeze
    ALL = ROLES
    MANAGEMENT = %i[manager admin super_admin].freeze
    ADMINS = %i[admin super_admin].freeze

    # Alerts the app uses when it refuses a request.
    REFUSALS = [
      "Non autorisé·e.", "Not authorized", "Not authorized.", "Admins must use the Admin dashboard",
      "Vous ne pouvez pas changer le rôle de ce compte.", "Ce changement de rôle n'est pas permis.",
      "Vous ne pouvez pas réactiver ce compte.", "Vous ne pouvez pas désactiver ce compte.",
      "Vous ne pouvez pas réinitialiser le mot de passe de ce compte."
    ].freeze

    let(:actors) { ROLES.index_with { |role| role == :employee ? employee : create(:user, role) } }
    let(:service) { create(:fliip_service, purchase_date: 1.day.ago) }
    let(:other_employee) { create(:user) }

    def refused?
      response.status == 403 || REFUSALS.include?(flash[:alert])
    end

    # Runs the request with these feature switches on, then turns them off.
    def with_switches(*names)
      names.each { |name| FeatureSwitch.turn_on!(name) }
      yield
    ensure
      names.each { |name| FeatureSwitch.turn_off!(name) }
    end

    # Each row's request runs against records owned by someone else, so
    # "allowed" means the role itself is allowed, not the record's owner.
    def rows
      session_record = create(:session, fliip_service: service, user: other_employee)
      consultation   = create(:consultation, user: other_employee)
      associated     = create(:consultation, user: other_employee, fliip_user: service.fliip_user,
                                             fliip_service: create(:fliip_service, fliip_user: service.fliip_user))
      adjustment     = create(:service_usage_adjustment, fliip_service: service, user: other_employee)
      manager_target = create(:user, :manager)
      grouped        = create(:semi_prive_group, size: 2, trainer: other_employee).sessions.first
      others_timesheet = Timesheet.for(other_employee, Timesheet.default_period)
      # A fresh timesheet of someone else's in the first period, in a status.
      closed_timesheet = ->(status) { create(:timesheet, user: create(:user), status: status) }
      session_edit   = { session: { note: "x", present: "1", date: Date.current.iso8601, time: "15:00" } }
      consult_edit   = { consultation: { first_name: "A", last_name: "B", phone_number: "1", date: Date.current.iso8601, time: "09:00" } }

      {
        "S1 GET /seances/new"                => [ALL, -> { get new_seance_path }],
        "S1b GET /seances/semi-prive/client (switch off)" => [ADMINS, -> { get semi_prive_member_path(index: 1, fliip_user_id: service.fliip_user_id) }],
        "S1b GET /seances/semi-prive/client (switch on)"  => [ALL, -> { FeatureSwitch.turn_on!(:timesheet); get semi_prive_member_path(index: 1, fliip_user_id: service.fliip_user_id); FeatureSwitch.turn_off!(:timesheet) }],
        "S3 GET /sessions/:id/edit (other)"  => [ADMINS, -> { get edit_session_path(session_record) }],
        "S3 PATCH /sessions/:id (other)"     => [ADMINS, -> { patch session_path(session_record), params: session_edit }],
        "S4 GET /sessions/:id/row"           => [ALL, -> { get row_session_path(session_record) }],
        "S5 DELETE /sessions/:id/group (other)" => [ADMINS, -> { delete group_session_path(grouped) }],
        "S6 POST /refresh_clients"           => [ALL, -> { post refresh_clients_path }],
        "C3 GET /consultations/:id/edit (other)" => [ADMINS, -> { get edit_consultation_path(consultation) }],
        "C3 PATCH /consultations/:id (other)"    => [ADMINS, -> { patch consultation_path(consultation), params: consult_edit }],
        "C3b GET /consultations/:id/association" => [MANAGEMENT, -> { get association_consultation_path(consultation) }],
        "C4 GET /consultations/:id/row"          => [ALL, -> { get row_consultation_path(consultation) }],
        "C5 PATCH /consultations/:id/disassociate" => [ADMINS, -> { patch disassociate_consultation_path(associated) }],
        "C6 GET /consultations/associations"     => [MANAGEMENT, -> { get associations_consultations_path }],
        "C7 GET /consultations"                  => [MANAGEMENT, -> { get consultations_path }],
        "C8 PATCH /consultations/:id/no_purchase" => [MANAGEMENT, -> { patch no_purchase_consultation_path(consultation) }],
        "C9 PATCH /consultations/:id/undo_no_purchase" => [ADMINS, -> { patch undo_no_purchase_consultation_path(create(:consultation, :no_purchase)) }],
        "U0 GET /personnel"                  => [MANAGEMENT, -> { get users_path }],
        "U1 GET /personnel/:id (employee)"   => [MANAGEMENT, -> { get user_path(other_employee) }],
        "U2 GET /users/:id/edit (employee)"  => [ADMINS, -> { get edit_user_path(other_employee) }],
        "U3 PATCH role → employee (manager)" => [ADMINS, -> { patch role_user_path(manager_target), params: { user: { role: "employee" } } }],
        "U4 PATCH role → manager (employee)" => [ADMINS, -> { patch role_user_path(create(:user)), params: { user: { role: "manager" } } }],
        "U5 PATCH role → admin (manager)"    => [%i[super_admin], -> { patch role_user_path(create(:user, :manager)), params: { user: { role: "admin" } } }],
        "U6 PATCH deactivate (employee)"     => [MANAGEMENT, -> { patch deactivate_user_path(create(:user)) }],
        "U6 PATCH deactivate (manager)"      => [ADMINS, -> { patch deactivate_user_path(create(:user, :manager)) }],
        "U6 PATCH deactivate (admin)"        => [%i[super_admin], -> { patch deactivate_user_path(create(:user, :admin)) }],
        "U7 POST reset_password (employee)"  => [MANAGEMENT, -> { post reset_password_user_path(create(:user)) }],
        "U7 POST reset_password (manager)"   => [ADMINS, -> { post reset_password_user_path(create(:user, :manager)) }],
        "U7 POST reset_password (admin)"     => [%i[super_admin], -> { post reset_password_user_path(create(:user, :admin)) }],
        "D1 GET /dashboard"                  => [ALL, -> { get dashboard_path }],
        "A9 GET /confirmations"              => [ADMINS, -> { get confirmations_path }],
        "A10 PATCH /confirmations"           => [ADMINS, -> { patch confirm_confirmations_path, params: { session_ids: [session_record.id], semi_prive_group_ids: [grouped.semi_prive_group_id], consultation_ids: [consultation.id] } }],
        "L1 GET /allocations"                => [ADMINS, -> { get allocations_path }],
        "L2 GET /allocations/:id"            => [ADMINS, -> { get allocation_path(service.service_definition) }],
        "L3 PATCH /allocations"              => [ADMINS, -> { patch bulk_update_allocations_path, params: { allocations: { service.service_definition.id => { paid_sessions: 8, free_sessions: 1 } } } }],
        "J1 GET /jobs (Mission Control)"     => [ADMINS, -> { get "/jobs" }],
        "J2 GET /synchronisation"            => [ADMINS, -> { get sync_path }],
        "J3 POST /synchronisation"           => [ADMINS, -> { post sync_path }],
        "S1 GET /codes-inscription"          => [MANAGEMENT, -> { get signup_codes_path }],
        "S2 POST /codes-inscription"         => [MANAGEMENT, -> { post signup_codes_path }],
        "S3 PATCH deactivate"                => [MANAGEMENT, -> { patch deactivate_signup_code_path(create(:signup_code)) }],
        "O1 GET /echeances"                  => [MANAGEMENT, -> { get echeances_path }],
        "O2 GET /seances-recentes"           => [MANAGEMENT, -> { get recent_sessions_path }],
        "X1 GET /fliip_users"                => [ALL, -> { get fliip_users_path }],
        "X1 GET /fliip_users/:id"            => [ALL, -> { get fliip_user_path(service.fliip_user) }],
        "X2 POST fliip_users/:remote_id/refresh" => [ALL, -> { post refresh_fliip_user_path(service.fliip_user.remote_id) }],
        "X3 GET /fliip_services/:id"         => [ALL, -> { get fliip_service_path(service) }],
        "X4 POST service_usage_adjustments"  => [ADMINS, -> { post fliip_service_service_usage_adjustments_path(service), params: { service_usage_adjustment: { kind: "paid_bonus", amount: 1, note: "x", user_id: other_employee.id } } }],
        "X6 GET /mes-services"               => [ALL, -> { get my_services_path }],
        "W1 GET /feuille-de-temps (switch off)" => [ADMINS, -> { get timesheet_path }],
        "W1 GET /feuille-de-temps (switch on)"  => [ALL, -> { FeatureSwitch.turn_on!(:timesheet); get timesheet_path; FeatureSwitch.turn_off!(:timesheet) }],
        "W2 PATCH someone else's entered hours" => [ADMINS, -> { with_switches(:timesheet) { patch timesheet_entries_path(others_timesheet), params: { timesheet_entry: { worked_on: PayPeriod::FIRST_KEPT.iso8601, column: "admin", hours: "1" } } } }],
        "W2 PATCH someone else's entered hours (transmission on)" => [MANAGEMENT, -> { with_switches(:timesheet, :timesheet_transmission) { patch timesheet_entries_path(others_timesheet), params: { timesheet_entry: { worked_on: PayPeriod::FIRST_KEPT.iso8601, column: "admin", hours: "1" } } } }],
        # Notes on someone else's timesheet: admins, and managers once timesheet_transmission is on (ENG-82).
        "W3 POST /feuille-de-temps/notes"         => [ADMINS, -> { with_switches(:timesheet) { post timesheet_notes_path, params: { timesheet_note: { timesheet_id: others_timesheet.id, day: others_timesheet.starts_on, body: "x" } } } }],
        "W3 POST /feuille-de-temps/notes (transmission on)" => [MANAGEMENT, -> { with_switches(:timesheet, :timesheet_transmission) { post timesheet_notes_path, params: { timesheet_note: { timesheet_id: others_timesheet.id, day: others_timesheet.starts_on, body: "x" } } } }],
        # The owner's note: only admins delete someone else's note.
        "W4 DELETE /feuille-de-temps/notes/:id (transmission on)" => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { delete timesheet_note_path(create(:timesheet_note, timesheet: others_timesheet)) } }],
        "W5 GET /feuille-de-temps/notes/:id"      => [ADMINS, -> { with_switches(:timesheet) { get timesheet_note_path(create(:timesheet_note, timesheet: others_timesheet)) } }],
        "W5 GET /feuille-de-temps/notes/:id (transmission on)" => [MANAGEMENT, -> { with_switches(:timesheet, :timesheet_transmission) { get timesheet_note_path(create(:timesheet_note, timesheet: others_timesheet)) } }],
        # Editing the owner's note: only its author.
        "W6 GET /feuille-de-temps/notes/:id/edit (transmission on)" => [[], -> { with_switches(:timesheet, :timesheet_transmission) { get edit_timesheet_note_path(create(:timesheet_note, timesheet: others_timesheet)) } }],
        "W7 PATCH /feuille-de-temps/notes/:id (transmission on)"    => [[], -> { with_switches(:timesheet, :timesheet_transmission) { patch timesheet_note_path(create(:timesheet_note, timesheet: others_timesheet)), params: { timesheet_note: { body: "x" } } } }],
        "W8 GET /feuilles-de-temps (switches off)" => [ADMINS, -> { get timesheets_path }],
        "W8 GET /feuilles-de-temps (transmission on)" => [MANAGEMENT, -> { with_switches(:timesheet, :timesheet_transmission) { get timesheets_path } }],
        "W9 GET /feuille-de-temps?personnel= (switches off)" => [ADMINS, -> { get timesheet_path(personnel: other_employee) }],
        # Super admins are apart: nobody else opens their timesheet.
        "W10 GET a super admin's timesheet (transmission on)" => [[], -> { with_switches(:timesheet, :timesheet_transmission) { get timesheet_path(personnel: create(:user, :super_admin)) } }],
        "W9 GET /feuille-de-temps?personnel= (transmission on)" => [MANAGEMENT, -> { with_switches(:timesheet, :timesheet_transmission) { get timesheet_path(personnel: other_employee) } }],
        # The old URL only redirects (ENG-243); the timesheet it lands on checks access.
        "W9 GET /feuilles-de-temps/personnel/:user_id (old URL, a redirect)" => [ALL, -> { get staff_timesheet_path(other_employee) }],
        # Statuses (ENG-83): admins only, switches on or off.
        "W11 POST /feuilles-de-temps/:id/verifier (transmission on)"    => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { post verify_timesheet_path(closed_timesheet.call(:fermee)) } }],
        "W11 POST /feuilles-de-temps/:id/rouvrir (transmission on)"     => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { post reopen_timesheet_path(closed_timesheet.call(:verifiee)) } }],
        "W11 POST /feuilles-de-temps/:id/transmettre (transmission on)" => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { post transmit_timesheet_path(closed_timesheet.call(:fermee)) } }],
        "W11 POST /feuilles-de-temps/:id/verifier (switches off)"       => [ADMINS, -> { post verify_timesheet_path(closed_timesheet.call(:fermee)) }],
        "W12 POST /feuilles-de-temps/transmettre (transmission on)"     => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { post transmit_period_timesheets_path(periode: PayPeriod::FIRST_KEPT.iso8601) } }],
        "W13 GET /feuilles-de-temps/telecharger/semaines (transmission on)" => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { get weekly_timesheets_csv_path(periode: PayPeriod::FIRST_KEPT.iso8601) } }],
        "W13 GET /feuilles-de-temps/telecharger/periode (transmission on)"  => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { get period_timesheets_csv_path(periode: PayPeriod::FIRST_KEPT.iso8601) } }],
        # A super admin's change to a Transmise timesheet (ENG-230): super admins only, no switch.
        "W14 POST /feuilles-de-temps/:id/modification-transmise" => [%i[super_admin], -> { with_switches(:timesheet, :timesheet_transmission) { post timesheet_transmitted_changes_path(closed_timesheet.call(:transmise)), params: { timesheet_log_entry: { day: PayPeriod::FIRST_KEPT.iso8601, column: "admin", after: "1", reason: "x" } } } }],
        "W14 POST /feuilles-de-temps/:id/modification-transmise (switches off)" => [%i[super_admin], -> { post timesheet_transmitted_changes_path(closed_timesheet.call(:transmise)), params: { timesheet_log_entry: { day: PayPeriod::FIRST_KEPT.iso8601, column: "admin", after: "1", reason: "x" } } }],
        # Hours corrections on someone else's timesheet (ENG-228): admins, and managers once
        # timesheet_corrections is on; computed columns for admins only.
        "W15 POST /feuille-de-temps/corrections (corrections off)" => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission) { post timesheet_corrections_path, params: { timesheet_correction: { timesheet_id: others_timesheet.id, column: "ceg", hours: "1", worked_on: (others_timesheet.starts_on - 3).iso8601, note: "x" } } } }],
        "W15 POST /feuille-de-temps/corrections (corrections on)"  => [MANAGEMENT, -> { with_switches(:timesheet, :timesheet_transmission, :timesheet_corrections) { post timesheet_corrections_path, params: { timesheet_correction: { timesheet_id: others_timesheet.id, column: "ceg", hours: "1", worked_on: (others_timesheet.starts_on - 3).iso8601, note: "x" } } } }],
        "W15 POST /feuille-de-temps/corrections, computed column (corrections on)" => [ADMINS, -> { with_switches(:timesheet, :timesheet_transmission, :timesheet_corrections) { post timesheet_corrections_path, params: { timesheet_correction: { timesheet_id: others_timesheet.id, column: "prive_present", hours: "1", worked_on: (others_timesheet.starts_on - 3).iso8601, note: "x" } } } }],
        "W16 DELETE /feuille-de-temps/corrections/:id (corrections on)" => [MANAGEMENT, -> { with_switches(:timesheet, :timesheet_transmission, :timesheet_corrections) { delete timesheet_correction_path(create(:timesheet_correction, timesheet: others_timesheet)) } }],
        # An automatic correction (ENG-229): nobody, it follows its séance.
        "W16 DELETE /feuille-de-temps/corrections/:id, automatic (corrections on)" => [[], -> { with_switches(:timesheet, :timesheet_transmission, :timesheet_corrections) { delete timesheet_correction_path(create(:timesheet_correction, :automatic, timesheet: Timesheet.for(other_employee, Timesheet.first_period.next))) } }],
        "P1 GET /mot-de-passe-oublie"        => [ALL, -> { get password_help_path }],
        "P2 GET /profil"                     => [ALL, -> { get profile_path }],
        "P2 PATCH /profil"                   => [ALL, -> { patch profile_path, params: { user: { phone: "514-555-0000" } } }],
        "P3 PATCH /profil/password"          => [ALL, -> { patch password_profile_path, params: { user: { current_password: "password123", password: "nouveau-mdp-123", password_confirmation: "nouveau-mdp-123" } } }],
        "T1 PATCH /theme"                    => [ALL, -> { patch theme_path, params: { theme: "light" } }],
        "X5 GET service_usage_adjustments/:id/edit" => [ADMINS, -> { get edit_fliip_service_service_usage_adjustment_path(service, adjustment) }],
        "X7 GET service_usage_adjustments/:id"      => [MANAGEMENT, -> { get fliip_service_service_usage_adjustment_path(service, adjustment) }]
      }
    end

    before do
      syncer = instance_double(FliipApi::UserSyncer)
      counts = { created: 0, updated: 0, unchanged: 0, flagged: 0 }
      allow(FliipApi::Client).to receive(:new).and_return(instance_double(FliipApi::Client))
      allow(FliipApi::UserSyncer).to receive(:new).and_return(syncer)
      allow(syncer).to receive(:call_by_remote_id) { |id| FliipApi::UserSyncer::Result.new(user: FliipUser.find_by!(remote_id: id), user_change: :unchanged, services: counts, contracts: counts) }
      allow(FliipApi::NewClients).to receive(:new).and_return(instance_double(FliipApi::NewClients, call: FliipApi::BatchSync::Summary.empty))
    end

    ROLES.each do |role|
      it "allows and refuses each route for #{role == :employee ? 'an employee' : "a #{role}"}" do
        actor = actors.fetch(role)

        rows.each do |label, (allowed_roles, request)|
          # A fresh session per row, so a refusal's flash can't leak into the next one.
          reset!
          sign_in actor
          request.call
          expect(refused?).to eq(!allowed_roles.include?(role)),
                              "#{label}: expected #{allowed_roles.include?(role) ? 'allowed' : 'refused'} (#{response.status} #{flash[:alert].inspect})"
        end
      end
    end

    it "keeps the super admin out of every role's reach but their own" do
      super_admin = create(:user, :super_admin)

      %i[employee manager admin].each do |role|
        reset!
        sign_in actors.fetch(role)
        get user_path(super_admin)
        expect(refused?).to be(true), role.to_s
        patch deactivate_user_path(super_admin)
        expect(super_admin.reload).to be_active
      end
    end
  end
end
