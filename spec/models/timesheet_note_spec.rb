require "rails_helper"

RSpec.describe TimesheetNote do
  before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

  let(:timesheet) { create(:timesheet) } # 20 Dec 2026 – 2 Jan 2027

  it "keeps a note on a day of the timesheet's period, without the spaces around it" do
    note = create(:timesheet_note, timesheet: timesheet, day: Date.new(2027, 1, 2), body: "  Formation CEG  ")

    expect(note.body).to eq("Formation CEG")
  end

  it "refuses a blank note" do
    note = build(:timesheet_note, timesheet: timesheet, body: "   ")

    expect(note).not_to be_valid
    expect(note.errors.full_messages).to include("La note ne peut pas être vide")
  end

  it "refuses a note longer than 1000 characters" do
    expect(build(:timesheet_note, timesheet: timesheet, body: "a" * 1001)).not_to be_valid
  end

  it "refuses a day outside the timesheet's period" do
    [ Date.new(2026, 12, 19), Date.new(2027, 1, 3) ].each do |day|
      note = build(:timesheet_note, timesheet: timesheet, day: day)

      expect(note).not_to be_valid, day.to_s
      expect(note.errors[:day]).to eq([ "doit être dans la période de la feuille de temps" ])
    end
  end

  describe "#revise" do
    let(:author) { timesheet.user }
    let(:note) { create(:timesheet_note, timesheet: timesheet, author: author, body: "Formation CEG") }

    it "saves the new text and marks who edited it and when" do
      editor = create(:user)
      travel 2.hours

      expect(note.revise("Formation CEG de 13 h à 15 h", by: editor)).to be(true)
      expect(note.reload).to have_attributes(body: "Formation CEG de 13 h à 15 h", author: author, editor: editor,
                                             edited_at: Time.current)
      expect(note).to be_edited
    end

    it "leaves a note unmarked when its text didn't change" do
      expect(note.revise("  Formation CEG ", by: author)).to be(true)
      expect(note.reload).not_to be_edited
      expect(note.editor).to be_nil
    end

    it "refuses a blank text and keeps the note as it was" do
      expect(note.revise(" ", by: author)).to be(false)
      expect(note.reload).to have_attributes(body: "Formation CEG", edited_at: nil)
    end
  end

  # The timesheet's log (ENG-82): only changes someone else makes.
  describe "the log" do
    let(:admin) { create(:user, :admin) }

    def log
      timesheet.log_entries.order(:id).map { |e| [ e.kind, e.author, e.day, e.before, e.after ] }
    end

    it "logs a note someone else adds, edits and deletes" do
      note = build(:timesheet_note, timesheet: timesheet, author: admin, body: "Vérifié")
      expect(note.add(by: admin)).to be(true)
      note.revise("Vérifié avec Marc", by: admin)
      note.remove(by: admin)

      day = timesheet.starts_on
      expect(log).to eq([
        [ "note_added", admin, day, nil, "Vérifié" ],
        [ "note_edited", admin, day, "Vérifié", "Vérifié avec Marc" ],
        [ "note_deleted", admin, day, "Vérifié avec Marc", nil ]
      ])
      expect(TimesheetNote.exists?(note.id)).to be(false)
    end

    it "logs nothing for the owner's own notes, or a note that didn't save" do
      note = build(:timesheet_note, timesheet: timesheet)
      note.add(by: timesheet.user)
      note.revise("Autre texte", by: timesheet.user)
      note.remove(by: timesheet.user)

      expect(build(:timesheet_note, timesheet: timesheet, author: admin, body: " ").add(by: admin)).to be(false)
      expect(log).to be_empty
    end
  end
end
