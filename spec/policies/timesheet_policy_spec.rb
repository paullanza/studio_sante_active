require "rails_helper"

RSpec.describe TimesheetPolicy, type: :policy do
  let(:period) { PayPeriod.new(PayPeriod::FIRST_KEPT) }

  def own_timesheet(user)
    build(:timesheet, user: user, starts_on: period.starts_on)
  end

  context "with the timesheet switch on" do
    before { FeatureSwitch.turn_on!(:timesheet) }

    %i[employee manager admin super_admin].each do |role|
      it "lets a#{'n' if %i[employee admin].include?(role)} #{role} see their own timesheet" do
        user = user_for(role)

        expect(described_class.new(user, Timesheet)).to permit_action(:mine)
        expect(described_class.new(user, own_timesheet(user))).to permit_action(:show)
      end

      it "keeps a#{'n' if %i[employee admin].include?(role)} #{role} out of someone else's" do
        expect(described_class.new(user_for(role), own_timesheet(create(:user)))).to forbid_action(:show)
      end
    end
  end

  context "with the timesheet switch off" do
    %i[employee manager].each do |role|
      it "hides the timesheet from a#{'n' if role == :employee} #{role}" do
        user = user_for(role)

        expect(described_class.new(user, Timesheet)).to forbid_action(:mine)
        expect(described_class.new(user, own_timesheet(user))).to forbid_action(:show)
      end
    end

    %i[admin super_admin].each do |role|
      it "still shows a#{'n' if role == :admin} #{role} their own timesheet" do
        user = user_for(role)

        expect(described_class.new(user, Timesheet)).to permit_action(:mine)
        expect(described_class.new(user, own_timesheet(user))).to permit_action(:show)
      end
    end

    it "treats a switch row with no enabled_at as off" do
      create(:feature_switch, name: "timesheet", enabled_at: nil)

      expect(described_class.new(user_for(:employee), Timesheet)).to forbid_action(:mine)
    end
  end

  describe "admin details" do
    %i[admin super_admin].each do |role|
      it "shows a#{'n' if role == :admin} #{role} the unconfirmed markers and « Catégorie à définir »" do
        user = user_for(role)

        expect(described_class.new(user, own_timesheet(user))).to permit_actions(%i[show_unconfirmed show_category_to_define])
      end
    end

    %i[employee manager].each do |role|
      it "hides them from a#{'n' if role == :employee} #{role}, switch on" do
        FeatureSwitch.turn_on!(:timesheet)
        user = user_for(role)

        expect(described_class.new(user, own_timesheet(user))).to forbid_actions(%i[show_unconfirmed show_category_to_define])
      end
    end
  end

  describe "entered hours" do
    # Inside the first kept period: 20 Dec 2026 – 2 Jan 2027.
    before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

    context "with the timesheet switch on" do
      before { FeatureSwitch.turn_on!(:timesheet) }

      %i[employee manager admin super_admin].each do |role|
        it "lets a#{'n' if %i[employee admin].include?(role)} #{role} enter hours on their own timesheet, up to today" do
          user = user_for(role)
          policy = described_class.new(user, own_timesheet(user))

          expect(policy).to permit_action(:enter_hours)
          expect(policy.enter_hours_on?(Date.new(2026, 12, 23))).to be(true)
          expect(policy.enter_hours_on?(Date.new(2026, 12, 24))).to be(false)
        end

        it "keeps a#{'n' if %i[employee admin].include?(role)} #{role} from entering hours on someone else's" do
          policy = described_class.new(user_for(role), own_timesheet(create(:user)))

          expect(policy).to forbid_action(:enter_hours)
          expect(policy.enter_hours_on?(Date.new(2026, 12, 21))).to be(false)
        end
      end

      it "refuses once the timesheet is no longer open (Timesheet#open?)" do
        user = user_for(:employee)
        timesheet = own_timesheet(user)
        allow(timesheet).to receive(:open?).and_return(false)

        expect(described_class.new(user, timesheet)).to forbid_action(:enter_hours)
      end
    end

    context "with the timesheet switch off" do
      it "refuses an employee and a manager" do
        %i[employee manager].each do |role|
          user = user_for(role)

          expect(described_class.new(user, own_timesheet(user))).to forbid_action(:enter_hours)
        end
      end

      it "still lets an admin enter hours on their own timesheet" do
        user = user_for(:admin)

        expect(described_class.new(user, own_timesheet(user))).to permit_action(:enter_hours)
      end
    end
  end

  describe "Scope" do
    it "gives every role only their own timesheets" do
      mine = create(:user, :manager)
      own = create(:timesheet, user: mine)
      create(:timesheet)

      expect(described_class::Scope.new(mine, Timesheet).resolve).to contain_exactly(own)
    end
  end

  describe "the hours format switch" do
    before { FeatureSwitch.turn_on!(:timesheet) }

    %i[employee manager].each do |role|
      it "is hidden from a#{'n' if role == :employee} #{role} while timesheet_hhmm is off, and theirs once it is on" do
        policy = described_class.new(user_for(role), Timesheet)

        expect(policy).to forbid_action(:choose_hours_format)
        FeatureSwitch.turn_on!(:timesheet_hhmm)
        expect(policy).to permit_action(:choose_hours_format)
      end
    end

    %i[admin super_admin].each do |role|
      it "is a#{'n' if role == :admin} #{role}'s while timesheet_hhmm is off" do
        expect(described_class.new(user_for(role), Timesheet)).to permit_action(:choose_hours_format)
      end
    end

    it "needs the timesheet itself" do
      FeatureSwitch.turn_off!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_hhmm)

      expect(described_class.new(user_for(:employee), Timesheet)).to forbid_action(:choose_hours_format)
    end
  end
end
