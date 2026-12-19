require "rails_helper"

# « Feuilles de temps » (ENG-82): the period page and others' timesheets.
RSpec.describe "Feuilles de temps", type: :request do
  before { travel_to Time.zone.local(2027, 1, 6, 12, 0) } # in the period of 3–16 Jan 2027

  let(:period) { PayPeriod.new(Date.new(2027, 1, 3)) }
  let(:trainer) { create(:user, first_name: "Julie", last_name: "Tremblay") }
  let(:manager) { create(:user, :manager) }
  let(:turbo) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }

  def switches_on
    FeatureSwitch.turn_on!(:timesheet)
    FeatureSwitch.turn_on!(:timesheet_transmission)
  end

  def page
    Nokogiri::HTML(response.body)
  end

  # { name => [[week, Admin, CEG, Comptoir, Ent. privé, Semi-privé, Serv. spéciaux, Total], …] }
  def rows
    page.css("tbody.timesheet-period__staff").to_h do |body|
      [ body.at_css(".timesheet-period__name a").text,
        body.css("tr").map { |tr| tr.css("td:not([rowspan])").map { |td| td.text.strip } } ]
    end
  end

  def enter(sheet, worked_on, hours, column: "admin")
    patch timesheet_entries_path(sheet), params: { timesheet_entry: { worked_on: worked_on, column: column, hours: hours } }, headers: turbo
  end

  describe "the period page" do
    it "redirects to sign-in when signed out" do
      get timesheets_path

      expect(response).to redirect_to(new_user_session_path)
    end

    context "as a manager, switches on" do
      before do
        switches_on
        sign_in manager
      end

      it "lists every staff member in two rows with the hours by pay category, each linking to their timesheet" do
        prive = create(:fliip_service)
        create(:session, user: trainer, fliip_service: prive).update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
        create(:consultation, user: trainer, occurred_at: Time.zone.local(2027, 1, 12, 10, 0))
        Timesheet.for(trainer, period).enter_hours(worked_on: Date.new(2027, 1, 4), column: :ceg, hours: "1,5")

        get timesheets_path(periode: "2027-01-03")

        expect(response).to have_http_status(:ok)
        expect(rows["Julie Tremblay"]).to eq([
          [ "Sem. 1", "", "1,5", "", "1", "", "", "2,5" ],
          [ "Sem. 2", "", "", "", "1", "", "", "1" ]
        ])
        expect(rows.keys).to include(manager.full_name)
        expect(page.at_css("a:contains('Julie Tremblay')")["href"]).to eq(timesheet_path(personnel: trainer, periode: "2027-01-03"))
        expect(page.at_css("a:contains('#{manager.full_name}')")["href"]).to eq(timesheet_path(periode: "2027-01-03"))
      end

      # ENG-243: inactive staff without hours in the period are hidden.
      it "keeps inactive staff with hours in the period, rows and footer, and leaves out the super admin" do
        Timesheet.for(trainer, period).enter_hours(worked_on: Date.new(2027, 1, 4), column: :ceg, hours: "1,5")
        trainer.update!(active: false)
        boss = create(:user, :super_admin)

        get timesheets_path

        expect(rows.keys).to include("Julie Tremblay", manager.full_name)
        expect(rows.keys).not_to include(boss.full_name)
        expect(page.at_css("tfoot.timesheet-period__footer td.timesheet-period__total").text.strip).to eq("1,5")
      end

      it "hides inactive staff without hours in the period, ajustements included" do
        gone = create(:user, first_name: "Paul", last_name: "Parti", active: false)
        balanced = create(:user, first_name: "Rita", last_name: "Retraite", active: false)
        create(:timesheet_correction, timesheet: Timesheet.for(balanced, period), hours: 1)
        trainer.update!(active: false)

        get timesheets_path

        expect(rows.keys).not_to include(gone.full_name, "Julie Tremblay")
        expect(rows.keys).to include(balanced.full_name)
      end

      it "opens an earlier period, but nothing before 20 December 2026" do
        get timesheets_path(periode: "2026-11-08")

        expect(page.at_css("select#periode option[selected]")["value"]).to eq("2026-12-20")
      end

      it "shows « Feuilles de temps » in the nav" do
        get timesheets_path

        expect(page.css("nav.top-nav a[href='#{timesheets_path}']")).to be_present
      end
    end

    it "refuses a manager while timesheet_transmission is off" do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in manager

      get timesheets_path

      expect(flash[:alert]).to eq("Non autorisé·e.")
    end

    it "refuses an employee, switches on" do
      switches_on
      sign_in trainer

      get timesheets_path

      expect(flash[:alert]).to eq("Non autorisé·e.")
    end

    it "opens for an admin with the switches off, without the super admins" do
      boss = create(:user, :super_admin)
      trainer
      sign_in create(:user, :admin)

      get timesheets_path

      expect(response).to have_http_status(:ok)
      expect(rows.keys).to include("Julie Tremblay")
      expect(rows.keys).not_to include(boss.full_name)
    end

    it "lists a super admin only to themself" do
      boss = create(:user, :super_admin)
      other_boss = create(:user, :super_admin)
      sign_in boss

      get timesheets_path

      expect(rows.keys).to include(boss.full_name)
      expect(rows.keys).not_to include(other_boss.full_name)
    end
  end

  describe "someone else's timesheet" do
    let(:theirs) { Timesheet.for(trainer, period) }

    context "as a manager, switches on" do
      before do
        switches_on
        sign_in manager
      end

      it "opens it with their name and a link back to the period page" do
        get timesheet_path(personnel: trainer, periode: "2027-01-03")

        expect(response).to have_http_status(:ok)
        expect(page.at_css(".timesheet-header__name").text).to eq("Julie Tremblay")
        expect(page.css("a[href='#{timesheets_path(periode: '2027-01-03')}']")).to be_present
        expect(page.css("table.ts input.grid-cell")).to be_present
      end

      it "changes their entered hours while open, logs it and shows the log" do
        theirs.enter_hours(worked_on: Date.new(2027, 1, 5), column: :admin, hours: "1", by: trainer)

        enter(theirs, "2027-01-05", "2")

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('target="timesheet_log"')
        expect(theirs.log_entries.sole).to have_attributes(author: manager, kind: "hours", before: "1.0", after: "2.0")

        get timesheet_path(personnel: trainer, periode: "2027-01-03")
        entry = page.at_css("#timesheet_log .ts-log__entry")
        expect(entry.at_css(".ts-log__tag").text).to eq("Heures")
        expect(entry.at_css(".ts-log__about").text).to eq("mar. 05/01")
        expect(entry.at_css(".ts-log__what").text.squish).to eq("Admin 1 h → 2 h")
        expect(entry.at_css(".ts-log__who").text).to eq(manager.full_name)
      end

      it "goes back to their timesheet without Turbo" do
        patch timesheet_entries_path(theirs), params: { timesheet_entry: { worked_on: "2027-01-05", column: "admin", hours: "1" } }

        expect(response).to redirect_to(timesheet_path(personnel: trainer, periode: "2027-01-03"))
      end

      it "adds a note on their timesheet, logged" do
        post timesheet_notes_path, params: { timesheet_note: { timesheet_id: theirs.id, day: "2027-01-05", body: "Vu avec Julie" } }, headers: turbo

        expect(response).to have_http_status(:ok)
        expect(theirs.notes.sole).to have_attributes(author: manager, body: "Vu avec Julie")
        expect(theirs.log_entries.sole).to have_attributes(kind: "note_added", after: "Vu avec Julie")
      end

      it "refuses changes once the timesheet is closed" do
        earlier = Timesheet.for(trainer, PayPeriod.new(Date.new(2026, 12, 20)))

        enter(earlier, "2026-12-21", "2")

        expect(flash[:alert]).to eq("Non autorisé·e.")
        expect(earlier.entries).to be_empty

        get timesheet_path(personnel: trainer, periode: "2026-12-20")
        expect(page.css("table.ts input.grid-cell")).to be_empty
      end

      it "refuses the super admin's timesheet" do
        get timesheet_path(personnel: create(:user, :super_admin))

        expect(flash[:alert]).to eq("Non autorisé·e.")
      end
    end

    context "as an admin" do
      let(:admin) { create(:user, :admin) }

      before { sign_in admin }

      it "changes entered hours on a closed timesheet, and deletes the owner's note, both logged" do
        earlier = Timesheet.for(trainer, PayPeriod.new(Date.new(2026, 12, 20)))
        note = create(:timesheet_note, timesheet: earlier, day: Date.new(2026, 12, 21), body: "Formation")

        enter(earlier, "2026-12-21", "2", column: "comptoir")
        delete timesheet_note_path(note), headers: turbo

        expect(earlier.entries.sole).to have_attributes(column: "comptoir", hours: 2)
        expect(earlier.notes).to be_empty
        expect(earlier.log_entries.pluck(:kind)).to contain_exactly("hours", "note_deleted")
      end

      it "can't type over computed hours" do
        enter(theirs, "2027-01-05", "2", column: "prive_present")

        expect(response).to have_http_status(:unprocessable_entity)
        expect(theirs.entries).to be_empty
      end
    end

    it "refuses an employee, switches on" do
      switches_on
      sign_in create(:user)

      get timesheet_path(personnel: trainer)

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(Timesheet.where(user: trainer)).to be_empty
    end

    it "shows no log on my own timesheet while nobody else changed it" do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in trainer

      get timesheet_path

      expect(page.css("#timesheet_log .ts-log__entry")).to be_empty
      expect(page.at_css("#timesheet_log").text).to include("Aucune modification par une autre personne.")
    end
  end

  # ENG-83: statuses on both pages, and the admin's « Vérifier »,
  # « Rouvrir » and « Transmettre ».
  describe "statuses" do
    let(:first_period) { PayPeriod.new(Date.new(2026, 12, 20)) }
    let(:admin) { create(:user, :admin) }
    let(:closed) do
      Timesheet.for(trainer, first_period).tap { |t| t.close!(now: Time.zone.local(2027, 1, 4, 0, 0)) }
    end

    # Staff since before the first period, so its page lists them.
    before { [ trainer, admin ].each { |user| user.update_columns(created_at: Time.zone.local(2026, 12, 1)) } }

    def status_of(name)
      page.css("tbody.timesheet-period__staff").find { |body| body.at_css(".timesheet-period__name a").text == name }
          &.at_css(".timesheet-period__status")&.text&.strip
    end

    it "opens the period page on the oldest period not yet Transmise, with each status" do
      closed
      sign_in admin

      get timesheets_path

      expect(page.at_css("select#periode option[selected]")["value"]).to eq("2026-12-20")
      expect(status_of("Julie Tremblay")).to eq("Fermée")
      expect(status_of(admin.full_name)).to eq("Ouverte")
    end

    it "opens the period page on the current period once every timesheet of the first is Transmise" do
      closed.transmit!(by: admin)
      sign_in admin

      get timesheets_path

      expect(page.at_css("select#periode option[selected]")["value"]).to eq("2027-01-03")
    end

    it "lets an admin verify, reopen and transmit, each logged, then changes nothing more" do
      sign_in admin

      get timesheet_path(personnel: trainer, periode: "2026-12-20")
      closed
      get timesheet_path(personnel: trainer, periode: "2026-12-20")
      expect(page.css(".timesheet-status form").map { |f| f["action"] }).to eq([ verify_timesheet_path(closed), transmit_timesheet_path(closed) ])

      post verify_timesheet_path(closed)
      expect(response).to redirect_to(timesheet_path(personnel: trainer, periode: "2026-12-20"))
      expect(closed.reload.status).to eq("verifiee")

      post reopen_timesheet_path(closed)
      expect(closed.reload.status).to eq("fermee")

      post transmit_timesheet_path(closed)
      expect(closed.reload.status).to eq("transmise")
      expect(closed.log_entries.where(kind: "status").pluck(:after)).to eq(%w[fermee verifiee fermee transmise])

      get timesheet_path(personnel: trainer, periode: "2026-12-20")
      expect(page.at_css(".timesheet-status .badge").text).to eq("Transmise")
      expect(page.css(".timesheet-status form")).to be_empty
      statuses = page.css("#timesheet_log .ts-log--status")
      expect(statuses.map { |entry| entry.at_css(".ts-log__what").text.squish })
        .to eq([ "Fermée → Transmise", "Vérifiée → Fermée", "Fermée → Vérifiée", "Ouverte → Fermée" ])
      expect(statuses.last.at_css(".ts-log__who").text).to eq("Automatique")

      post verify_timesheet_path(closed)
      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(closed.reload.status).to eq("transmise")
    end

    it "refuses an admin's change of entered hours once Transmise" do
      closed.transmit!(by: admin)
      sign_in admin

      enter(closed, "2026-12-21", "2")

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(closed.entries).to be_empty
    end

    it "transmits every Vérifiée timesheet of the period from the period page" do
      closed.verify!(by: admin)
      other = Timesheet.for(create(:user), first_period).tap { |t| t.close!(now: Time.zone.local(2027, 1, 4)) }
      sign_in admin

      get timesheets_path(periode: "2026-12-20")
      expect(page.css("form[action='#{transmit_period_timesheets_path(periode: '2026-12-20')}']")).to be_present

      post transmit_period_timesheets_path(periode: "2026-12-20")

      expect(response).to redirect_to(timesheets_path(periode: "2026-12-20"))
      expect(flash[:notice]).to eq("1 feuille de temps transmise.")
      expect([ closed.reload.status, other.reload.status ]).to eq(%w[transmise fermee])
    end

    it "still counts and transmits an inactive staff member's Vérifiée timesheet without hours, hidden from the list" do
      closed.verify!(by: admin)
      trainer.update!(active: false)
      sign_in admin

      get timesheets_path(periode: "2026-12-20")
      expect(page.at_css(".timesheet-status__text").text.squish).to eq("1 feuille de temps vérifiée à transmettre.")
      expect(status_of("Julie Tremblay")).to be_nil

      post transmit_period_timesheets_path(periode: "2026-12-20")
      expect(closed.reload.status).to eq("transmise")
    end

    context "as a manager, switches on" do
      before do
        switches_on
        sign_in manager
      end

      it "shows the statuses but no admin buttons, and refuses the status changes" do
        closed.verify!(by: admin)

        get timesheets_path(periode: "2026-12-20")
        expect(status_of("Julie Tremblay")).to eq("Vérifiée")
        expect(page.css("form[action^='#{transmit_period_timesheets_path}']")).to be_empty

        get timesheet_path(personnel: trainer, periode: "2026-12-20")
        expect(page.at_css(".timesheet-status .badge").text).to eq("Vérifiée")
        expect(page.css(".timesheet-status form")).to be_empty

        post reopen_timesheet_path(closed)
        post transmit_timesheet_path(closed)
        post transmit_period_timesheets_path(periode: "2026-12-20")
        expect(closed.reload.status).to eq("verifiee")
      end
    end

    it "hides the status from the owner while timesheet_transmission is off, and shows it once on" do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in trainer

      get timesheet_path
      expect(page.css(".timesheet-status")).to be_empty

      FeatureSwitch.turn_on!(:timesheet_transmission)
      get timesheet_path
      expect(page.at_css(".timesheet-status .badge").text).to eq("Ouverte")
    end
  end

  describe "« ‹ Précédent » / « Suivant › »" do
    let!(:anne) { create(:user, first_name: "Anne", last_name: "Bégin") }
    let!(:zoe) { create(:user, first_name: "Zoé", last_name: "Zed") }
    let(:admin) { create(:user, :admin, first_name: "Marc", last_name: "Lavoie") }

    def pager
      nav = page.at_css("nav.staff-pager")
      nav && { previous: nav.at_css("a[rel=prev]")&.[]("href"), next: nav.at_css("a[rel=next]")&.[]("href"),
               position: nav.at_css(".staff-pager__position")&.text&.strip }
    end

    before { create(:user, :super_admin, first_name: "Boss", last_name: "Côté") }

    it "goes through the period page's list, for the same period, greyed out at the ends" do
      sign_in admin
      # Bégin, Lavoie (the admin), Zed: the super admin isn't in the list.
      get timesheet_path(personnel: anne, periode: "2027-01-03")
      expect(pager).to eq(previous: nil, next: timesheet_path(periode: "2027-01-03"), position: "1 sur 3")

      get timesheet_path(personnel: admin, periode: "2027-01-03")
      expect(pager).to eq(previous: timesheet_path(personnel: anne, periode: "2027-01-03"),
                          next: timesheet_path(personnel: zoe, periode: "2027-01-03"), position: "2 sur 3")

      get timesheet_path(personnel: zoe, periode: "2027-01-03")
      expect(pager[:next]).to be_nil
    end

    it "shows for a manager once timesheet_transmission is on" do
      switches_on
      sign_in manager

      get timesheet_path(personnel: anne)

      expect(pager[:next]).to be_present
    end

    # ENG-243: one URL, and the pager and the staff menu on every timesheet.
    it "is on my own « Feuille de temps » too, at my place in the list, with the staff menu and the back link" do
      sign_in admin

      get timesheet_path(periode: "2027-01-03")

      expect(pager).to eq(previous: timesheet_path(personnel: anne, periode: "2027-01-03"),
                          next: timesheet_path(personnel: zoe, periode: "2027-01-03"), position: "2 sur 3")
      menu = page.at_css("form.staff-picker")
      expect(menu["action"]).to eq(timesheet_path)
      expect(menu.at_css("input[name=periode]")["value"]).to eq("2027-01-03")
      expect(menu.css("select#personnel option").map { |o| [ o.text, o["value"] ] })
        .to eq([ [ "Anne Bégin", anne.id.to_s ], [ "Marc Lavoie", admin.id.to_s ], [ "Zoé Zed", zoe.id.to_s ] ])
      expect(menu.at_css("option[selected]").text).to eq("Marc Lavoie")
      expect(page.at_css("a[href='#{timesheets_path(periode: '2027-01-03')}']").text).to eq("‹ Feuilles de temps")
      expect(page.at_css("nav.top-nav a[aria-current='page']")["href"]).to eq(timesheet_path)
    end

    it "starts « Suivant › » at the first when I'm not on the list, and puts me first in the menu" do
      # Only Anne was staff in the period before; the admin's account came after it.
      anne.update_columns(created_at: Time.zone.local(2026, 12, 1))
      sign_in admin

      get timesheet_path(periode: "2026-12-20")

      expect(pager).to eq(previous: nil, next: timesheet_path(personnel: anne, periode: "2026-12-20"), position: nil)
      expect(page.css("select#personnel option").map(&:text)).to eq([ "Marc Lavoie", "Anne Bégin" ])
    end

    it "keeps the staff member when the period changes" do
      sign_in admin

      get timesheet_path(personnel: anne, periode: "2027-01-03")

      picker = page.at_css(".period-picker form")
      expect(picker.at_css("input[type=hidden][name=personnel]")["value"]).to eq(anne.id.to_s)
      expect(page.at_css(".period-picker a[rel=prev]")["href"]).to eq(timesheet_path(personnel: anne, periode: "2026-12-20"))
      expect(page.at_css("nav.top-nav a[href='#{timesheet_path}'][aria-current]")).to be_nil
    end

    it "names who each button opens, in full in its title" do
      sign_in admin

      get timesheet_path(periode: "2027-01-03")

      previous = page.at_css("nav.staff-pager a[rel=prev]")
      expect(previous.at_css(".staff-pager__label").text).to eq("‹ Précédent")
      expect(previous.at_css(".staff-pager__name").text).to eq("Anne Bégin")
      expect(previous["title"]).to eq("Anne Bégin")
      expect(page.at_css("nav.staff-pager a[rel=next] .staff-pager__name").text).to eq("Zoé Zed")
    end

    it "keeps an inactive staff member with hours in the pager and the menu" do
      zoe.update!(active: false)
      Timesheet.for(zoe, PayPeriod.new(Date.new(2027, 1, 3))).enter_hours(worked_on: Date.new(2027, 1, 4), column: :admin, hours: "1")
      sign_in admin

      get timesheet_path(periode: "2027-01-03")

      expect(page.css("select#personnel option").map(&:text)).to eq([ "Anne Bégin", "Marc Lavoie", "Zoé Zed" ])
    end

    it "skips inactive staff without hours in the pager and the menu, but still opens their timesheet" do
      zoe.update!(active: false)
      sign_in admin

      get timesheet_path(periode: "2027-01-03")
      expect(pager).to eq(previous: timesheet_path(personnel: anne, periode: "2027-01-03"), next: nil, position: "2 sur 2")
      expect(page.css("select#personnel option").map(&:text)).to eq([ "Anne Bégin", "Marc Lavoie" ])

      get timesheet_path(personnel: zoe, periode: "2027-01-03")
      expect(response).to have_http_status(:ok)
      expect(pager).to eq(previous: nil, next: timesheet_path(personnel: anne, periode: "2027-01-03"), position: nil)
      expect(page.css("select#personnel option").map(&:text)).to eq([ "Zoé Zed", "Anne Bégin", "Marc Lavoie" ])
    end

    it "gives an employee neither, nor the back link" do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in anne

      get timesheet_path

      expect(pager).to be_nil
      expect(page.at_css("form.staff-picker")).to be_nil
      expect(page.at_css("a[href^='#{timesheets_path}']")).to be_nil
      expect(page.at_css(".period-picker input[name=personnel]")).to be_nil
    end

    it "refuses an employee someone else's timesheet" do
      FeatureSwitch.turn_on!(:timesheet)
      sign_in anne

      get timesheet_path(personnel: zoe)

      expect(flash[:alert]).to eq("Non autorisé·e.")
    end
  end

  describe "the old URL" do
    it "redirects for good to « Feuille de temps » with `?personnel=`, keeping the period and the open panel" do
      get "/feuilles-de-temps/personnel/#{trainer.id}?periode=2027-01-03&jour=2027-01-05&autre=x"

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to(timesheet_path(personnel: trainer, periode: "2027-01-03", jour: "2027-01-05"))
    end

    it "redirects without a period too" do
      get staff_timesheet_path(trainer)

      expect(response).to redirect_to(timesheet_path(personnel: trainer))
    end
  end

  describe "the hh:mm line" do
    before do
      create(:session, user: trainer, fliip_service: create(:fliip_service), duration: 0.5)
        .update_columns(occurred_at: Time.zone.local(2027, 1, 5, 9, 0))
    end

    it "shows under the hours on someone else's timesheet and on the period page for an admin" do
      sign_in create(:user, :admin)

      get timesheet_path(personnel: trainer)
      expect(page.css(".timesheet-tile .ts-hhmm").map(&:text)).to include("0h30")

      get timesheets_path(periode: "2027-01-03")
      expect(page.css("tbody.timesheet-period__staff .ts-hhmm").map(&:text)).to include("0h30")
    end

    it "stays hidden from a manager while timesheet_hhmm is off" do
      switches_on
      sign_in manager

      get timesheet_path(personnel: trainer)

      expect(page.css(".ts-hhmm")).to be_empty
    end
  end

  # ENG-243: the period page as payroll reads it.
  describe "the period page's weeks, ajustements, notes and footer" do
    let(:colleague) { create(:user, first_name: "Anne", last_name: "Bergeron") }

    before do
      Timesheet.for(trainer, period).enter_hours(worked_on: Date.new(2027, 1, 4), column: :ceg, hours: "1,5")
      create(:session, user: colleague, fliip_service: create(:fliip_service))
        .update_columns(occurred_at: Time.zone.local(2027, 1, 12, 9, 0))
      create(:timesheet_correction, timesheet: Timesheet.for(trainer, period), column: "ceg", hours: 1)
      create_list(:timesheet_note, 2, timesheet: Timesheet.for(trainer, period))
    end

    def body_for(name)
      page.css("tbody.timesheet-period__staff").find { |body| body.at_css(".timesheet-period__name a").text == name }
    end

    # A cell's text without its hh:mm line, which admins see.
    def bare(cell)
      cell.dup.tap { |copy| copy.css(".ts-hhmm").remove }.text.strip
    end

    shared_examples "the payroll view" do
      it "marks week 1's ajustements with « ± », and gives the period and the note count across both weeks" do
        get timesheets_path(periode: "2027-01-03")

        julie = body_for("Julie Tremblay")
        expect(julie.css("tr").first.css("td:not([rowspan])").map { |td| bare(td) })
          .to eq([ "Sem. 1", "", "2,5± (dont +1 ajust.)", "", "", "", "", "2,5± (dont +1 ajust.)" ])
        expect(julie.at_css(".timesheet-period__adj")["title"]).to eq("dont +1 ajust.")
        expect(bare(julie.at_css(".timesheet-period__period"))).to eq("2,5")
        expect(julie.at_css(".timesheet-period__notes").text.squish).to eq("✎ 2 notes")
        expect(body_for("Anne Bergeron").at_css(".timesheet-period__notes").text.strip).to be_empty
      end

      it "adds everyone shown up in a two-row footer, with the period" do
        get timesheets_path(periode: "2027-01-03")

        footer = page.css("tfoot.timesheet-period__footer tr")
        expect(footer.first.at_css("th").text).to eq("Total (#{page.css('tbody.timesheet-period__staff').size})")
        expect(footer.map { |tr| bare(tr.at_css("td.timesheet-period__total")) }).to eq(%w[2,5 1])
        expect(bare(footer.first.at_css(".timesheet-period__period"))).to eq("3,5")
      end

      it "underlines each pay category's column in its colour" do
        get timesheets_path(periode: "2027-01-03")

        expect(page.css("th.timesheet-period__category").map { |th| th.text.strip })
          .to eq([ "Admin", "CEG", "Comptoir", "Ent. privé", "Semi-privé", "Serv. spéciaux", "Total", "Période" ])
      end
    end

    context "as a manager, switches on" do
      before do
        switches_on
        FeatureSwitch.turn_on!(:timesheet_corrections)
        sign_in manager
      end

      it_behaves_like "the payroll view"
    end

    context "as an admin" do
      before { sign_in create(:user, :admin) }

      it_behaves_like "the payroll view"

      it "has no bulk actions: « Transmettre » works on the whole period" do
        get timesheets_path(periode: "2027-01-03")

        expect(page.css("table.timesheet-period input[type=checkbox]")).to be_empty
      end
    end
  end
end
