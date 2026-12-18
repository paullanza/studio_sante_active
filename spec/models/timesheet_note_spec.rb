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
end
