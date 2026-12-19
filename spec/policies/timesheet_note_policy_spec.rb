require "rails_helper"

RSpec.describe TimesheetNotePolicy, type: :policy do
  # Inside the first kept period, 20 Dec 2026 – 2 Jan 2027, so it is open.
  before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

  def note_on(timesheet, author: timesheet.user)
    build(:timesheet_note, timesheet: timesheet, author: author)
  end

  context "with the timesheet switch on" do
    before { FeatureSwitch.turn_on!(:timesheet) }

    %i[employee manager admin super_admin].each do |role|
      it "lets a#{'n' if %i[employee admin].include?(role)} #{role} add, edit and delete their own notes on their open timesheet" do
        user = user_for(role)

        expect(described_class.new(user, note_on(create(:timesheet, user: user)))).to permit_actions(%i[show create update destroy])
      end
    end

    %i[employee manager].each do |role|
      it "keeps a#{'n' if role == :employee} #{role} off someone else's timesheet while timesheet_transmission is off" do
        expect(described_class.new(user_for(role), note_on(create(:timesheet)))).to forbid_actions(%i[show create update destroy])
      end
    end

    it "keeps the owner from editing or deleting a note someone else wrote on their timesheet" do
      me = create(:user)
      note = note_on(create(:timesheet, user: me), author: create(:user, :admin))

      expect(described_class.new(me, note)).to permit_actions(%i[show create])
      expect(described_class.new(me, note)).to forbid_actions(%i[update destroy])
    end

    it "refuses adding, editing and deleting, but still shows the note, once the timesheet is no longer open (Timesheet#open?)" do
      me = create(:user)
      note = note_on(create(:timesheet, user: me))
      allow(note.timesheet).to receive(:open?).and_return(false)

      expect(described_class.new(me, note)).to forbid_actions(%i[create update destroy])
      expect(described_class.new(me, note)).to permit_action(:show)
    end
  end

  context "with the timesheet switch off" do
    it "refuses an employee and a manager everything" do
      %i[employee manager].each do |role|
        user = user_for(role)

        expect(described_class.new(user, note_on(create(:timesheet, user: user)))).to forbid_actions(%i[show create update destroy])
      end
    end

    it "still lets an admin and a super admin add notes to their own timesheet" do
      %i[admin super_admin].each do |role|
        user = user_for(role)

        expect(described_class.new(user, note_on(create(:timesheet, user: user)))).to permit_actions(%i[create update destroy])
      end
    end
  end

  # Others' timesheets (ENG-82).
  describe "notes on someone else's timesheet" do
    before { FeatureSwitch.turn_on!(:timesheet) }

    let(:theirs) { create(:timesheet) }

    context "with the timesheet_transmission switch on" do
      before { FeatureSwitch.turn_on!(:timesheet_transmission) }

      it "lets a manager add notes and edit and delete their own while open, not the owner's" do
        manager = user_for(:manager)

        expect(described_class.new(manager, note_on(theirs, author: manager))).to permit_actions(%i[show create update destroy])
        expect(described_class.new(manager, note_on(theirs))).to forbid_actions(%i[update destroy])
      end

      it "keeps a manager from adding notes once closed" do
        manager = user_for(:manager)
        note = note_on(theirs, author: manager)
        allow(note.timesheet).to receive(:open?).and_return(false)

        expect(described_class.new(manager, note)).to permit_action(:show)
        expect(described_class.new(manager, note)).to forbid_actions(%i[create update destroy])
      end
    end

    %i[admin super_admin].each do |role|
      it "lets a#{'n' if role == :admin} #{role} add notes at any time and delete anyone's, but edit only their own" do
        user = user_for(role)
        allow(theirs).to receive(:open?).and_return(false)

        expect(described_class.new(user, note_on(theirs, author: user))).to permit_actions(%i[show create update destroy])
        expect(described_class.new(user, note_on(theirs))).to permit_action(:destroy)
        expect(described_class.new(user, note_on(theirs))).to forbid_action(:update)
      end

      it "keeps a#{'n' if role == :admin} #{role} from adding or deleting notes once Transmise (ENG-83)" do
        user = user_for(role)
        theirs.update_columns(status: Timesheet.statuses[:transmise])

        expect(described_class.new(user, note_on(theirs, author: user))).to permit_action(:show)
        expect(described_class.new(user, note_on(theirs, author: user))).to forbid_actions(%i[create update destroy])
        expect(described_class.new(user, note_on(theirs))).to forbid_action(:destroy)
      end
    end
  end
end
