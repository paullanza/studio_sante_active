require "rails_helper"

RSpec.describe "Users", type: :request do
  let!(:employee)    { create(:user) }
  let!(:colleague)   { create(:user) }
  let!(:manager)     { create(:user, :manager) }
  let!(:other_manager) { create(:user, :manager) }
  let!(:admin)       { create(:user, :admin) }
  let!(:other_admin) { create(:user, :admin) }
  let!(:super_admin) { create(:user, :super_admin) }

  def everyone
    { employee:, colleague:, manager:, other_manager:, admin:, other_admin:, super_admin: }
  end

  def profile_params(**overrides)
    { user: { first_name: "Nouveau", email: "nouveau-#{SecureRandom.hex(3)}@example.com",
              password: "changed123", role: "super_admin", active: "0" }.merge(overrides) }
  end

  context "when signed out" do
    it "redirects to sign-in" do
      get user_path(employee)
      expect(response).to redirect_to(new_user_session_path)
      patch deactivate_user_path(employee)
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "GET /users/:id" do
    {
      employee: %i[employee],
      manager: %i[employee colleague manager other_manager admin other_admin],
      admin: %i[employee colleague manager other_manager admin other_admin],
      super_admin: %i[employee colleague manager other_manager admin other_admin super_admin]
    }.each do |viewer, visible|
      it "shows a #{viewer} only the profiles they may see" do
        sign_in everyone[viewer]

        everyone.each do |name, user|
          get user_path(user)
          expect(response.status == 200).to eq(visible.include?(name)), "#{viewer} viewing #{name}"
        end
      end
    end

    it "sends a refused viewer back with an alert" do
      sign_in employee
      get user_path(colleague)

      expect(response).to redirect_to(authenticated_root_path)
      expect(flash[:alert]).to eq("Non autorisé·e.")
    end
  end

  describe "GET /personnel" do
    def listed_ids(view = "tableau")
      selector = view == "tableau" ? "table.personnel-table tbody tr td:first-child a" : "a.staff-card"
      Nokogiri::HTML(response.body).css(selector).map { |a| a["href"] }
    end

    %i[manager admin super_admin].each do |viewer|
      it "opens each view for #{viewer}" do
        sign_in everyone[viewer]

        %w[tableau fiches].each do |view|
          get users_path(vue: view)
          expect(response).to have_http_status(:ok), view
        end
      end
    end

    it "sends an employee back with the alert" do
      sign_in employee
      get users_path

      expect(response).to redirect_to(authenticated_root_path)
    end

    it "lists everyone but the super admin to a manager, active by default" do
      colleague.update!(active: false)
      sign_in manager

      get users_path(vue: "tableau")
      # The list is only visible in the markup.
      expect(listed_ids).to include(user_path(employee), user_path(other_manager), user_path(admin))
      expect(listed_ids).not_to include(user_path(super_admin), user_path(colleague))

      get users_path(vue: "fiches", statut: "inactifs")
      expect(listed_ids("fiches")).to eq([ user_path(colleague) ])

      get users_path(vue: "tableau", statut: "tous", role: "manager")
      expect(listed_ids).to contain_exactly(user_path(manager), user_path(other_manager))
    end

    context "with a month" do
      before { travel_to Time.zone.local(2026, 12, 6, 12, 0) }

      def month_heading
        Nokogiri::HTML(response.body).at_css(".month-nav h2").text.strip
      end

      def next_link
        Nokogiri::HTML(response.body).at_css(".month-nav a[rel=next]")
      end

      it "shows the current month by default, with a way forward to next month" do
        sign_in admin
        get users_path

        expect(month_heading).to eq("Décembre 2026")
        expect(next_link["href"]).to include("mois=2027-01")
      end

      it "goes forward to next month, and no further" do
        sign_in admin

        get users_path(mois: "2027-01")
        expect(month_heading).to eq("Janvier 2027")
        expect(next_link).to be_nil

        get users_path(mois: "2027-02")
        expect(month_heading).to eq("Janvier 2027")
      end

      it "fills the columns with the month's figures and today's services" do
        client = create(:fliip_user)
        ended = create(:fliip_service, fliip_user: client, start_date: Date.new(2026, 9, 1), expire_date: Date.new(2026, 12, 15))
        create(:fliip_service, fliip_user: client, start_date: Date.new(2026, 12, 10), expire_date: Date.new(2027, 6, 10))
        suspended = create(:fliip_service, purchase_status: "S")
        [ ended, suspended ].each { |service| create(:service_usage_adjustment, :free_bonus, fliip_service: service, user: employee) }
        sign_in admin

        get users_path(vue: "tableau", statut: "tous", role: "employee")

        row = Nokogiri::HTML(response.body).css("table.personnel-table tbody tr").find { |tr| tr.at_css("a")["href"] == user_path(employee) }
        cells = row.css("td").map { |td| td.text.squish }
        expect(cells[2..5]).to eq([ "1", "1", "0", "1 / 1" ]) # the ending service is behind too
      end
    end
  end

  describe "a staff member's page" do
    before { travel_to Time.zone.local(2026, 11, 26, 12, 0) }

    let(:service) { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 20, free_sessions: 5)) }

    def seance(time, **attrs)
      create(:session, fliip_service: service, user: employee, **attrs).tap { |s| s.update_columns(occurred_at: time) }
    end

    def stats
      Nokogiri::HTML(response.body).css("#activity_totals_user_#{employee.id} .stat").to_h do |stat|
        [ stat.at_css(".stat__label").text.strip, stat.at_css(".stat__value").text.strip ]
      end
    end

    it "totals the period's séances by outcome and in hours, and its consultations" do
      seance(Time.zone.local(2026, 11, 23, 9, 0))
      seance(Time.zone.local(2026, 11, 23, 10, 0), duration: 0.5)
      seance(Time.zone.local(2026, 11, 24, 9, 0), present: false)
      seance(Time.zone.local(2026, 11, 25, 9, 0)).update_columns(session_type: "paid", present: false, confirmed: true)
      create(:consultation, user: employee, occurred_at: Time.zone.local(2026, 11, 24, 15, 0), present: false)
      sign_in manager

      get user_path(employee)

      expect(stats).to include("Présent·e" => "2", "Absence" => "1", "-24h" => "1", "heures de séance" => "3,5 h",
                               "consultations, absent·e" => "1")
    end

    it "shows what is confirmed or not to admins only" do
      seance(Time.zone.local(2026, 11, 23, 9, 0))
      create(:consultation, user: employee, occurred_at: Time.zone.local(2026, 11, 24, 15, 0))
      flags = -> { Nokogiri::HTML(response.body).css(".flag--unconfirmed").map(&:text) }

      sign_in manager
      get user_path(employee)
      expect(stats.keys).not_to include("séances confirmées", "consultations confirmées")
      expect(flags.call).to be_empty

      sign_in admin
      get user_path(employee)
      expect(stats).to include("séances confirmées" => "0 / 1", "consultations confirmées" => "0 / 1")
      expect(flags.call).to eq([ "2 non confirmée(s)" ])
    end

    it "keeps each period to Sunday through Saturday" do
      seance(Time.zone.local(2026, 11, 21, 23, 0))
      seance(Time.zone.local(2026, 11, 22, 0, 30))
      sign_in admin

      get user_path(employee)
      expect(stats["Présent·e"]).to eq("1")

      get user_path(employee, periode: "2026-11-08")
      expect(stats["Présent·e"]).to eq("1")
    end

    it "lists the services they work on in the Services tab" do
      seance(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in employee

      get user_path(employee, tab: "services")

      expect(response.body).to include(fliip_service_path(service))
    end

    it "redraws the totals after a séance is edited on the page" do
      record = seance(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in admin

      patch session_path(record), params: { context: "personnel", trainer_id: employee.id,
                                            session: { note: "x", present: "0", duration: "1.0", date: "2026-11-23", time: "09:00" } },
                                  headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

      expect(response.body).to include(%(target="activity_totals_user_#{employee.id}"))
    end

    it "never draws another staff member's totals for an employee" do
      record = seance(Time.zone.local(2026, 11, 23, 9, 0))
      sign_in employee

      patch session_path(record), params: { context: "personnel", trainer_id: manager.id,
                                            session: { note: "x", present: "1", duration: "1.0", date: "2026-11-23", time: "09:00" } },
                                  headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

      expect(response.body).not_to include("activity_totals_user_#{manager.id}")
      expect(response.body).to include("activity_totals_user_#{employee.id}")
    end

    it "redraws the totals after a consultation is deleted on the page" do
      consultation = create(:consultation, user: employee, occurred_at: Time.zone.local(2026, 11, 24, 15, 0))
      sign_in admin

      delete consultation_path(consultation), params: { context: "personnel" }, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

      expect(response.body).to include(%(target="activity_totals_user_#{employee.id}"))
    end
  end

  describe "editing profiles" do
    {
      employee: %i[employee],
      manager: %i[manager],
      admin: %i[employee colleague manager other_manager admin other_admin],
      super_admin: %i[employee colleague manager other_manager admin other_admin super_admin]
    }.each do |editor, editable|
      it "lets a #{editor} edit only the profiles they may" do
        sign_in everyone[editor]

        everyone.each do |name, user|
          unless name == editor
            get edit_user_path(user)
            expect(response.status == 200).to eq(editable.include?(name)), "#{editor} editing #{name}"
          end

          patch user_path(user), params: profile_params
          expect(user.reload.first_name == "Nouveau").to eq(editable.include?(name)), "#{editor} updating #{name}"
          user.update_columns(first_name: "Avant")
        end
      end
    end

    it "saves an admin's edit of someone else's details, and says so in French" do
      sign_in admin

      patch user_path(employee), params: { user: { first_name: "Nouveau" } }

      expect(employee.reload.first_name).to eq("Nouveau")
      expect(response).to redirect_to(user_path(employee))
      expect(flash[:notice]).to eq("Profil mis à jour.")
    end

    it "changes the email only on your own profile, never someone else's" do
      [ [ super_admin, admin ], [ admin, employee ], [ manager, employee ], [ colleague, employee ] ].each do |editor, user|
        sign_in editor
        patch user_path(user), params: profile_params(email: "refuse@example.com")
        expect(user.reload.email).not_to eq("refuse@example.com"), "#{editor.role} on #{user.role}"
      end

      sign_in admin
      patch user_path(admin), params: profile_params(email: "moi@example.com")
      expect(admin.reload.email).to eq("moi@example.com")
    end

    it "leaves the email field off someone else's edit page" do
      sign_in admin
      get edit_user_path(employee)

      expect(response.body).not_to include("user[email]")
    end

    it "sends your own edit page to « Mon profil »" do
      sign_in admin
      get edit_user_path(admin)

      expect(response).to redirect_to(profile_path)
    end

    it "never changes the password, role or active flag" do
      sign_in super_admin

      patch user_path(employee), params: profile_params

      employee.reload
      expect(employee.valid_password?("changed123")).to be false
      expect(employee).to be_employee
      expect(employee).to be_active
    end

    it "sends a visible profile that can't be edited back with an alert" do
      sign_in manager
      get edit_user_path(employee)

      expect(response).to redirect_to(user_path(employee))
      expect(flash[:alert]).to eq("Non autorisé·e.")
    end

    it "re-renders the profile with errors when a field is invalid" do
      sign_in employee
      patch user_path(employee), params: { user: { first_name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "re-renders the edit page when an admin leaves a field invalid" do
      sign_in admin
      patch user_path(employee), params: { user: { first_name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(employee.reload.first_name).to be_present
    end
  end

  describe "role changes" do
    def change_role(user, role)
      patch role_user_path(user), params: { user: { role: role } }
    end

    it "lets admins switch employees and managers, with a French notice" do
      sign_in admin

      change_role(manager, "employee")
      expect(manager.reload).to be_employee
      expect(response).to redirect_to(user_path(manager))
      expect(flash[:notice]).to eq("#{manager.first_name} est maintenant employé·e.")

      change_role(employee, "manager")
      expect(employee.reload).to be_manager
      expect(flash[:notice]).to eq("#{employee.first_name} est maintenant gestionnaire.")
    end

    it "stops admins from making admins or changing an admin, themself included" do
      sign_in admin

      change_role(manager, "admin")
      expect(manager.reload).to be_manager
      expect(flash[:alert]).to eq("Ce changement de rôle n'est pas permis.")

      change_role(other_admin, "manager")
      expect(other_admin.reload).to be_admin
      expect(flash[:alert]).to eq("Vous ne pouvez pas changer le rôle de ce compte.")

      change_role(admin, "manager")
      expect(admin.reload).to be_admin
    end

    it "lets the super admin make and unmake admins" do
      sign_in super_admin

      change_role(other_manager, "admin")
      expect(other_manager.reload).to be_admin
      change_role(admin, "manager")
      expect(admin.reload).to be_manager
      change_role(employee, "admin")
      expect(employee.reload).to be_admin
    end

    it "refuses the current role, an unknown role and super admin" do
      sign_in super_admin

      [ "manager", "boss", "super_admin" ].each do |role|
        change_role(manager, role)
        expect(manager.reload).to be_manager, role
        expect(flash[:alert]).to eq("Ce changement de rôle n'est pas permis."), role
      end
    end

    it "never changes the super admin" do
      sign_in super_admin

      change_role(super_admin, "manager")

      expect(super_admin.reload).to be_super_admin
      expect(flash[:alert]).to eq("Vous ne pouvez pas changer le rôle de ce compte.")
    end

    it "is refused to managers and employees" do
      [ manager, employee ].each do |user|
        sign_in user
        change_role(colleague, "manager")
        expect(colleague.reload).to be_employee
      end
    end
  end

  describe "activation" do
    # The deactivated user is signed out on their next request: specced in
    # spec/requests/role_access_spec.rb (« a user deactivated mid-session »).
    {
      employee: [],
      manager: %i[employee colleague],
      admin: %i[employee colleague manager other_manager],
      super_admin: %i[employee colleague manager other_manager admin other_admin]
    }.each do |actor, allowed|
      it "lets a #{actor} deactivate and reactivate only the users they may" do
        sign_in everyone[actor]

        everyone.each do |name, user|
          patch deactivate_user_path(user)
          expect(user.reload.active).to eq(!allowed.include?(name)), "#{actor} deactivating #{name}"

          user.update_columns(active: false)
          patch activate_user_path(user)
          expect(user.reload.active).to eq(allowed.include?(name)), "#{actor} activating #{name}"
          user.update_columns(active: true)
        end
      end
    end

    it "says what happened in French" do
      sign_in manager

      patch deactivate_user_path(employee)
      expect(flash[:notice]).to eq("Compte désactivé.")
      patch activate_user_path(employee)
      expect(flash[:notice]).to eq("Compte réactivé.")

      patch deactivate_user_path(other_manager)
      expect(flash[:alert]).to eq("Vous ne pouvez pas désactiver ce compte.")
      patch activate_user_path(other_manager)
      expect(flash[:alert]).to eq("Vous ne pouvez pas réactiver ce compte.")
    end

    it "shows « Accès » only to those who may change something" do
      sign_in manager
      get user_path(employee)
      # The section is only visible in the markup.
      expect(Nokogiri::HTML(response.body).at_css(".staff-access")).to be_present

      get user_path(other_manager)
      expect(Nokogiri::HTML(response.body).at_css(".staff-access")).to be_nil
    end
  end

  describe "POST /personnel/:id/reset_password" do
    # The password only exists in the page, so reading it means reading the markup.
    def shown_password
      Nokogiri::HTML(response.body).at_css(".password-reveal__value")&.text&.strip
    end

    {
      employee: [],
      manager: %i[employee colleague],
      admin: %i[employee colleague manager other_manager],
      super_admin: %i[employee colleague manager other_manager admin other_admin]
    }.each do |actor, allowed|
      it "lets a #{actor} reset only the passwords they may" do
        sign_in everyone[actor]

        everyone.each do |name, user|
          post reset_password_user_path(user)

          if allowed.include?(name)
            expect(response).to have_http_status(:ok), "#{actor} resetting #{name}"
            expect(shown_password).to match(/\A[#{Regexp.escape(PasswordGenerator::CHARACTERS.join)}]{12}\z/)
            expect(user.reload.valid_password?(shown_password)).to be(true), "#{actor} resetting #{name}"
          else
            expect(response).to be_redirect, "#{actor} resetting #{name}"
            expect(user.reload.valid_password?("password123")).to be(true), "#{actor} resetting #{name}"
          end
        end
      end
    end

    it "refuses your own, pointing to the page in French" do
      sign_in admin
      post reset_password_user_path(admin)

      expect(response).to redirect_to(user_path(admin))
      expect(flash[:alert]).to eq("Vous ne pouvez pas réinitialiser le mot de passe de ce compte.")
      expect(admin.reload.valid_password?("password123")).to be(true)
    end

    it "is never cached and keeps the password out of the URL and flash" do
      sign_in manager
      post reset_password_user_path(employee)

      expect(response.headers["Cache-Control"]).to include("no-store")
      expect(request.path).to eq(reset_password_user_path(employee))
      expect(flash).to be_empty
    end

    it "ends remember-me" do
      employee.remember_me!
      sign_in manager
      post reset_password_user_path(employee)

      expect(employee.reload.remember_created_at).to be_nil
    end

    it "signs the person out of their other sessions" do
      sign_in employee
      get user_path(employee)
      expect(response).to have_http_status(:ok)

      manager_session = open_session
      sign_in manager # applies to the next request, made in the manager's session
      manager_session.post reset_password_user_path(employee)
      expect(manager_session.response).to have_http_status(:ok)

      get user_path(employee)
      expect(response).to redirect_to(new_user_session_path)
    end
  end
end
