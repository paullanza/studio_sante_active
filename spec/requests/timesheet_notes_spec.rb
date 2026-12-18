require "rails_helper"

RSpec.describe "Notes de la feuille de temps", type: :request do
  # In the period of 3–16 Jan 2027, open until the end of Sunday 17 January.
  before do
    travel_to Time.zone.local(2027, 1, 6, 14, 30)
    FeatureSwitch.turn_on!(:timesheet)
    sign_in me
  end

  let(:me) { create(:user, first_name: "Julie", last_name: "Tremblay") }
  let(:timesheet) { Timesheet.for(me, PayPeriod.new(Date.new(2027, 1, 3))) }
  let(:turbo) { { "Accept" => "text/vnd.turbo-stream.html" } }

  def add_note(body, day: "2027-01-05", sheet: timesheet, headers: turbo)
    post timesheet_notes_path, params: { timesheet_note: { timesheet_id: sheet.id, day: day, body: body } }, headers: headers
  end

  def notes_cell(date)
    Nokogiri::HTML(response.body).at_css("#notes-#{date}")
  end

  describe "adding a note" do
    it "adds it to the day and draws the day's Notes cell again" do
      add_note("Formation CEG")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(timesheet.notes.sole).to have_attributes(day: Date.new(2027, 1, 5), body: "Formation CEG", author: me)
      expect(response.body).to include('target="notes-2027-01-05"')
    end

    it "goes back to the timesheet's period without Turbo" do
      add_note("Formation CEG", headers: {})

      expect(response).to redirect_to(timesheet_path(periode: "2027-01-03"))
      expect(flash[:notice]).to eq("Note ajoutée.")
    end

    it "refuses a blank note and shows the error in the open form" do
      add_note("  ")

      expect(response).to have_http_status(:unprocessable_content)
      expect(TimesheetNote.count).to eq(0)
      expect(response.body).to include("ne peut pas être vide")
    end

    it "is refused on someone else's timesheet" do
      other = Timesheet.for(create(:user), PayPeriod.new(Date.new(2027, 1, 3)))
      add_note("Pas à moi", sheet: other, headers: {})

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetNote.count).to eq(0)
    end

    it "is refused once the timesheet is locked, from the Monday after the period" do
      past = Timesheet.for(me, PayPeriod.new(Date.new(2026, 12, 20)))
      add_note("Trop tard", day: "2026-12-28", sheet: past, headers: {})

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetNote.count).to eq(0)
    end

    it "is still allowed on the Sunday after the period" do
      travel_to Time.zone.local(2027, 1, 17, 23, 30)
      add_note("Dernière minute")

      expect(timesheet.notes.count).to eq(1)
    end

    it "is refused while the timesheet switch is off" do
      FeatureSwitch.turn_off!(:timesheet)
      add_note("Formation CEG", headers: {})

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetNote.count).to eq(0)
    end
  end

  describe "deleting a note" do
    it "deletes my own note and draws the day's Notes cell again" do
      note = create(:timesheet_note, timesheet: timesheet, author: me, day: Date.new(2027, 1, 5))

      delete timesheet_note_path(note), headers: turbo

      expect(response).to have_http_status(:ok)
      expect(TimesheetNote.exists?(note.id)).to be(false)
      expect(response.body).to include('target="notes-2027-01-05"')
    end

    it "is refused for a note someone else wrote" do
      note = create(:timesheet_note, timesheet: timesheet, author: create(:user, :admin))

      delete timesheet_note_path(note)

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetNote.exists?(note.id)).to be(true)
    end

    it "is refused once the timesheet is locked" do
      note = create(:timesheet_note, timesheet: timesheet, author: me)
      travel_to Time.zone.local(2027, 1, 18, 0, 0)

      delete timesheet_note_path(note)

      expect(flash[:alert]).to eq("Non autorisé·e.")
      expect(TimesheetNote.exists?(note.id)).to be(true)
    end
  end

  describe "on the timesheet" do
    it "lists a day's notes oldest first, each with its author, date and time" do
      create(:timesheet_note, timesheet: timesheet, author: me, day: Date.new(2027, 1, 5), body: "Premier")
      travel_to Time.zone.local(2027, 1, 6, 15, 45)
      create(:timesheet_note, timesheet: timesheet, author: me, day: Date.new(2027, 1, 5), body: "Second")

      get timesheet_path

      notes = notes_cell("2027-01-05").css(".ts-note")
      expect(notes.map { |n| n.at_css(".ts-note__body").text }).to eq(%w[Premier Second])
      expect(notes.map { |n| n.at_css(".ts-note__meta").text }).to eq([ "Julie Tremblay · 06/01/2027 14:30", "Julie Tremblay · 06/01/2027 15:45" ])
    end

    it "offers « Ajouter une note » and « Supprimer » while the timesheet is open" do
      create(:timesheet_note, timesheet: timesheet, author: me, day: Date.new(2027, 1, 5))

      get timesheet_path

      expect(notes_cell("2027-01-05").at_css(".ts-note__delete")).to be_present
      expect(notes_cell("2027-01-12").at_css("form[action='#{timesheet_notes_path}']")).to be_present
    end

    it "shows the notes of a locked timesheet without either" do
      past = Timesheet.for(me, PayPeriod.new(Date.new(2026, 12, 20)))
      create(:timesheet_note, timesheet: past, author: me, day: Date.new(2026, 12, 28), body: "Ancienne")

      get timesheet_path(periode: "2026-12-20")

      cell = notes_cell("2026-12-28")
      expect(cell.at_css(".ts-note__body").text).to eq("Ancienne")
      expect(cell.at_css(".ts-note__delete, form")).to be_nil
    end
  end
end
