require "rails_helper"

# Hours corrections by hand on « Feuille de temps » (ENG-228).
RSpec.describe "Hours corrections", type: :request do
  # Inside the first kept period (20 Dec 2026 – 2 Jan 2027), its current one.
  before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

  let(:period) { PayPeriod.new(PayPeriod::FIRST_KEPT) }
  let(:owner) { create(:user, first_name: "Julie", last_name: "Tremblay") }
  let(:timesheet) { Timesheet.for(owner, period) }
  let(:turbo) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }

  def switches_on(*names)
    names.each { |name| FeatureSwitch.turn_on!(name) }
  end

  def add(sheet = timesheet, column: "ceg", hours: "1,5", worked_on: "2026-12-10", note: "Cours oublié", reason: nil, headers: {})
    attributes = { timesheet_id: sheet.id, column: column, hours: hours, worked_on: worked_on, note: note }
    attributes[:reason] = reason if reason
    post timesheet_corrections_path, params: { timesheet_correction: attributes }, headers: headers
  end

  def page
    Nokogiri::HTML(response.body)
  end

  it "redirects to sign-in when signed out" do
    add

    expect(response).to redirect_to(new_user_session_path)
    expect(TimesheetCorrection.count).to eq(0)
  end

  context "as the owner, timesheet_corrections on" do
    before do
      switches_on(:timesheet, :timesheet_corrections)
      sign_in owner
    end

    it "adds a correction to their current timesheet, unlogged, and counts it in the totals" do
      add

      expect(response).to redirect_to(timesheet_path(periode: period.to_param))
      expect(flash[:notice]).to eq("Ajustement ajouté.")
      expect(TimesheetCorrection.sole).to have_attributes(author: owner, column: "ceg", hours: BigDecimal("1.5"),
                                                          worked_on: Date.new(2026, 12, 10), note: "Cours oublié")
      expect(timesheet.log_entries).to be_empty
      expect(Timesheet.find(timesheet.id).hours.by_category[:ceg]).to eq(1.5)
    end

    it "shows the « Ajustements » row with its count, and its panel with the list and the form" do
      create(:timesheet_correction, timesheet: timesheet, column: "ceg", hours: -0.5, note: "Compté deux fois")

      get timesheet_path

      expect(page.at_css("tr.ts__adjust th").text.squish).to start_with("Ajustements")
      expect(page.at_css("tr.ts__adjust .ts__mark--adjust").text.squish).to eq("1 ajustement")
      expect(page.at_css("tr.ts__adjust a.ts__open")["href"]).to eq(timesheet_path(periode: period.to_param, jour: "ajustements"))
      expect(page.at_css("#ajustements .ts-adjustment").text.squish).to include("-0,5 h", "CEG · pour le dim. 13/12/2026", "« Compté deux fois »")
      expect(page.at_css("#ajustements-panel[hidden] #timesheet_correction_form form")).to be_present
      expect(page.css("#timesheet_correction_form select option").map { |o| o["value"] }).to eq(Timesheet::ENTERED_COLUMNS.map(&:to_s))
    end

    it "refuses a computed column" do
      add(column: "prive_present")

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetCorrection.count).to eq(0)
    end

    it "refuses a day worked inside the period, drawing the form again with its French error" do
      add(worked_on: "2026-12-21", headers: turbo)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("doit être avant la période de cette feuille de temps (avant le 20/12/2026)")
      expect(TimesheetCorrection.count).to eq(0)
    end

    it "refuses a correction without a note or with 0 hours, with the errors in the flash without Turbo" do
      add(note: "", hours: "0")

      expect(flash[:alert]).to include("Note ne peut pas être vide", "Heures ne peuvent pas être 0")
      expect(TimesheetCorrection.count).to eq(0)
    end

    it "removes their own correction while Ouverte" do
      correction = create(:timesheet_correction, timesheet: timesheet)

      delete timesheet_correction_path(correction)

      expect(flash[:notice]).to eq("Ajustement supprimé.")
      expect(TimesheetCorrection.count).to eq(0)
    end

    it "can't remove an admin's correction on a computed column" do
      correction = create(:timesheet_correction, :computed, timesheet: timesheet)

      delete timesheet_correction_path(correction)

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetCorrection.count).to eq(1)
    end

    it "refuses once the timesheet is Fermée" do
      timesheet.update_columns(status: Timesheet.statuses[:fermee])

      add

      expect(flash[:alert]).to eq("Non autorisé·e.")
    end

    it "shows no form or « Supprimer » once the timesheet is Fermée, but still the list" do
      create(:timesheet_correction, timesheet: timesheet)
      timesheet.update_columns(status: Timesheet.statuses[:fermee])

      get timesheet_path

      expect(page.at_css("#ajustements .ts-adjustment")).to be_present
      expect(page.at_css("#timesheet_correction_form")).to be_nil
      expect(page.at_css("#ajustements .ts-note__delete")).to be_nil
    end
  end

  context "as the owner, timesheet_corrections off" do
    before do
      switches_on(:timesheet)
      sign_in owner
    end

    it "refuses to add and hides the corrections" do
      create(:timesheet_correction, :computed, timesheet: timesheet)

      add
      expect(flash[:alert]).to eq("Non autorisé·e.")

      get timesheet_path
      expect(page.at_css("#ajustements")).to be_nil
      expect(page.at_css("tr.ts__adjust")).to be_nil
    end
  end

  context "as a manager on someone else's timesheet" do
    let(:manager) { create(:user, :manager, first_name: "Marc", last_name: "Bouchard") }

    before { sign_in manager }

    it "adds one while Ouverte, logged" do
      switches_on(:timesheet, :timesheet_transmission, :timesheet_corrections)

      add(hours: "-1")

      expect(response).to redirect_to(timesheet_path(personnel: owner, periode: period.to_param))
      expect(timesheet.log_entries.sole).to have_attributes(kind: "correction_added", author: manager, after: "-1.0", reason: "Cours oublié")
    end

    it "removes one, logged" do
      switches_on(:timesheet, :timesheet_transmission, :timesheet_corrections)
      correction = create(:timesheet_correction, timesheet: timesheet)

      delete timesheet_correction_path(correction)

      expect(timesheet.log_entries.sole).to have_attributes(kind: "correction_removed", author: manager, before: "1.5")
    end

    it "is refused while timesheet_corrections is off" do
      switches_on(:timesheet, :timesheet_transmission)

      add

      expect(flash[:alert]).to eq("Non autorisé·e.")
    end
  end

  context "as an admin, every switch off" do
    let(:admin) { create(:user, :admin) }

    before { sign_in admin }

    it "adds one on a computed column of someone's Fermée timesheet, logged, and sees it on the period page" do
      timesheet.update_columns(status: Timesheet.statuses[:fermee])

      add(column: "semi_present", hours: "2", note: "Semi-privé non enregistré")

      expect(TimesheetCorrection.sole).to have_attributes(column: "semi_present", author: admin)
      expect(timesheet.log_entries.sole.kind).to eq("correction_added")

      get timesheets_path(periode: period.to_param)
      week1 = page.css("tbody.timesheet-period__staff").find { |b| b.text.include?("Julie Tremblay") }.css("tr").first
      expect(week1.at_css(".timesheet-period__total").xpath("text()").text.strip).to eq("2")
    end

    it "offers every column in the form" do
      get timesheet_path(personnel: owner)

      expect(page.css("#timesheet_correction_form select option").map { |o| o["value"] }).to eq(Timesheet::COLUMNS.map(&:to_s))
    end

    it "is refused on a Transmise timesheet" do
      timesheet.update_columns(status: Timesheet.statuses[:transmise])

      add(reason: "x")

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetCorrection.count).to eq(0)
    end
  end

  context "as a super admin on a Transmise timesheet" do
    let(:super_admin) { create(:user, :super_admin, first_name: "Sophie", last_name: "Lavoie") }

    before do
      timesheet.update_columns(status: Timesheet.statuses[:transmise])
      sign_in super_admin
    end

    it "adds one with a reason, shown at the top of the timesheet" do
      add(reason: "Oubli à la transmission")

      expect(TimesheetCorrection.count).to eq(1)
      get timesheet_path(personnel: owner, periode: period.to_param)
      expect(page.at_css(".timesheet-changes").text).to include("Ajustement ajouté : CEG, +1,5 pour le jeu. 10/12/2026",
                                                                "Raison : « Oubli à la transmission »")
    end

    it "refuses one without a reason" do
      add(headers: turbo)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css("#timesheet_correction_reason").ancestors(".field").first.text).to include("ne peut pas être vide")
      expect(TimesheetCorrection.count).to eq(0)
    end

    it "removes one only with a reason" do
      correction = create(:timesheet_correction, timesheet: timesheet)

      delete timesheet_correction_path(correction)
      expect(flash[:alert]).to eq("Raison ne peut pas être vide")
      expect(TimesheetCorrection.count).to eq(1)

      delete timesheet_correction_path(correction), params: { timesheet_correction: { reason: "Payée deux fois" } }
      expect(TimesheetCorrection.count).to eq(0)
      expect(timesheet.transmitted_changes.sole.kind).to eq("transmitted_correction_removed")
    end
  end

  # ENG-243: ajustements live in their panel, which stays open.
  context "in the « Ajustements » panel" do
    before do
      switches_on(:timesheet, :timesheet_corrections)
      sign_in owner
    end

    def streams
      page.css("turbo-stream").to_h { |stream| [ stream["target"], Nokogiri::HTML.fragment(stream.at_css("template").inner_html) ] }
    end

    let(:changed_targets) do
      %w[timesheet_adjustments_row ajustements timesheet_totals timesheet_log timesheet_transmitted_changes flash]
    end

    it "draws the row, the panel, the totals and the journal again after adding one" do
      add(headers: turbo)

      expect(response).to have_http_status(:ok)
      expect(streams.keys).to eq(changed_targets)
      expect(streams["ajustements"].at_css(".ts-adjustment").text.squish).to include("+1,5 h", "CEG · pour le jeu. 10/12/2026")
      expect(streams["ajustements"].at_css("#timesheet_correction_form form")).to be_present
      expect(streams["timesheet_adjustments_row"].at_css(".ts__total").text).to eq("+1,5")
      expect(streams["flash"].text).to include("Ajustement ajouté.")
    end

    it "draws them again after removing one" do
      correction = create(:timesheet_correction, timesheet: timesheet)

      delete timesheet_correction_path(correction), headers: turbo

      expect(response).to have_http_status(:ok)
      expect(streams.keys).to eq(changed_targets)
      expect(streams["ajustements"].text).to include("Aucun ajustement.")
      expect(TimesheetCorrection.count).to eq(0)
    end

    it "counts them in week 1 of the top bar, saying how much" do
      create(:timesheet_correction, timesheet: timesheet, column: "ceg", hours: 1.5)

      get timesheet_path

      ceg = page.css(".timesheet-tile").find { |tile| tile.at_css(".timesheet-tile__label").text == "CEG" }
      expect(ceg.at_css(".timesheet-tile__value").text).to eq("1,5")
      expect(ceg.css(".timesheet-tile__weeks dd:not(.timesheet-tile__share)").map(&:text)).to eq(%w[1,5 0])
      expect(ceg.at_css(".timesheet-tile__share").text).to eq("(dont +1,5 ajust.)")
    end

    it "opens the panel from `?jour=ajustements`" do
      get timesheet_path(jour: "ajustements")

      expect(page.at_css("#ajustements-panel")["hidden"]).to be_nil
      expect(page.at_css(".ts-panel__journal")["hidden"]).not_to be_nil
    end

    context "as a super admin on a Transmise timesheet" do
      before do
        timesheet.update_columns(status: Timesheet.statuses[:transmise])
        sign_in create(:user, :super_admin)
      end

      it "draws the changes after transmission at the top again" do
        add(reason: "Oubli à la transmission", headers: turbo)

        expect(streams["timesheet_transmitted_changes"].at_css(".timesheet-change").text).to include("Oubli à la transmission")
      end

      it "keeps one without a reason, with the error in the flash" do
        correction = create(:timesheet_correction, timesheet: timesheet)

        delete timesheet_correction_path(correction), headers: turbo

        expect(response).to have_http_status(:unprocessable_content)
        expect(streams.keys).to eq(%w[flash])
        expect(streams["flash"].text).to include("Raison ne peut pas être vide")
        expect(TimesheetCorrection.count).to eq(1)
      end
    end
  end

  # Automatic corrections (ENG-229), made by the app for a late séance.
  context "an automatic correction on the owner's current timesheet" do
    let(:current) { Timesheet.for(owner, period.next) }
    let(:client) { create(:fliip_user, user_firstname: "Léa", user_lastname: "Roy") }
    let!(:correction) do
      create(:timesheet_correction, :automatic, timesheet: current,
                                                source: create(:session, user: owner, fliip_service: create(:fliip_service, fliip_user: client)))
    end

    before do
      travel_to Time.zone.local(2027, 1, 5, 17, 0)
      switches_on(:timesheet, :timesheet_transmission, :timesheet_corrections)
    end

    it "shows the owner its link and « Automatique », without « Supprimer »" do
      sign_in owner
      get timesheet_path

      item = page.at_css("#ajustements ##{ActionView::RecordIdentifier.dom_id(correction)}")
      expect(item.text).to include("Automatique", "« Séance du 21 déc. enregistrée après transmission »")
      link = item.at_css("a.ts-adjustment__source")
      expect(link.text).to eq("Séance : Léa Roy")
      expect(link["href"]).to eq(timesheet_path(periode: period.to_param))
      expect(item.at_css(".ts-note__delete")).to be_nil
    end

    %i[owner admin super_admin].each do |who|
      it "refuses removal by #{who == :owner ? 'the owner' : "a#{'n' if who == :admin} #{who}"}, with no « Supprimer »" do
        sign_in(who == :owner ? owner : create(:user, who))

        get timesheet_path(personnel: owner, periode: current.period.to_param) unless who == :owner
        get timesheet_path if who == :owner
        expect(page.at_css("##{ActionView::RecordIdentifier.dom_id(correction)} .ts-note__delete")).to be_nil

        delete timesheet_correction_path(correction)

        expect(flash[:alert]).to eq("Non autorisé·e.")
        expect(Timesheet.find(current.id).corrections_list).to eq([ correction ])
      end
    end

    it "shows the app's change to it in the log, « Automatique »" do
      TimesheetLogEntry.create!(timesheet: current, kind: "automatic_correction_changed", day: correction.worked_on,
                                column: "prive_present", before: "1.0", after: "1.5", reason: correction.note)
      sign_in create(:user, :admin)

      get timesheet_path(personnel: owner, periode: current.period.to_param)

      entry = page.at_css("#timesheet_log .ts-log__entry")
      expect(entry.at_css(".ts-log__tag").text).to eq("Ajustement auto.")
      expect(entry.at_css(".ts-log__about").text).to eq("pour le lun. 21/12/2026")
      expect(entry.at_css(".ts-log__what").text.squish).to eq("Ent. privé, Présent +1 h → +1,5 h")
      expect(entry.at_css(".ts-log__who").text).to eq("Automatique")
    end

    it "shows a new automatic correction in the log as « ajouté »" do
      TimesheetLogEntry.create!(timesheet: current, kind: "automatic_correction_changed", day: correction.worked_on,
                                column: "prive_present", before: "0.0", after: "1.0", reason: correction.note)
      sign_in create(:user, :admin)

      get timesheet_path(personnel: owner, periode: current.period.to_param)

      entry = page.at_css("#timesheet_log .ts-log__entry")
      expect(entry.at_css(".ts-log__what").text.squish).to eq("Ent. privé, Présent +1 h")
      expect(entry.at_css(".ts-log__why").text).to eq("Séance du 21 déc. enregistrée après transmission")
    end
  end
end
