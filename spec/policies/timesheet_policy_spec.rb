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
    end

    %i[employee manager].each do |role|
      it "keeps a#{'n' if role == :employee} #{role} out of someone else's while timesheet_transmission is off" do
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
      it "shows a#{'n' if role == :admin} #{role} « Catégorie à définir »" do
        user = user_for(role)

        expect(described_class.new(user, own_timesheet(user))).to permit_action(:show_category_to_define)
      end
    end

    %i[employee manager].each do |role|
      it "hides it from a#{'n' if role == :employee} #{role}, switch on" do
        FeatureSwitch.turn_on!(:timesheet)
        user = user_for(role)

        expect(described_class.new(user, own_timesheet(user))).to forbid_action(:show_category_to_define)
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
      end

      %i[employee manager].each do |role|
        it "keeps a#{'n' if role == :employee} #{role} from entering hours on someone else's while timesheet_transmission is off" do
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

  describe "show_deadline?" do
    # Inside the first kept period: 20 Dec 2026 – 2 Jan 2027.
    before do
      travel_to Time.zone.local(2026, 12, 23, 12, 0)
      FeatureSwitch.turn_on!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_transmission)
    end

    %i[employee manager].each do |role|
      it "shows a#{'n' if role == :employee} #{role} the deadline on their own open timesheet only" do
        user = user_for(role)
        closed = own_timesheet(user)
        allow(closed).to receive(:open?).and_return(false)

        expect(described_class.new(user, own_timesheet(user))).to permit_action(:show_deadline)
        expect(described_class.new(user, closed)).to forbid_action(:show_deadline)
      end
    end

    it "keeps it from a manager on someone else's" do
      expect(described_class.new(user_for(:manager), own_timesheet(create(:user)))).to forbid_action(:show_deadline)
    end

    %i[admin super_admin].each do |role|
      it "keeps it from a#{'n' if role == :admin} #{role}, who enters hours until Transmise" do
        user = user_for(role)

        expect(described_class.new(user, own_timesheet(user))).to forbid_action(:show_deadline)
      end
    end
  end

  # « Feuilles de temps » and others' timesheets (ENG-82).
  describe "someone else's timesheet" do
    # Inside the first kept period: 20 Dec 2026 – 2 Jan 2027.
    before do
      travel_to Time.zone.local(2026, 12, 23, 12, 0)
      FeatureSwitch.turn_on!(:timesheet)
    end

    let(:others) { own_timesheet(create(:user)) }

    def closed(timesheet)
      allow(timesheet).to receive(:open?).and_return(false)
      timesheet
    end

    context "with the timesheet_transmission switch off" do
      it "keeps a manager off the period page and others' timesheets" do
        policy = described_class.new(user_for(:manager), others)

        expect(described_class.new(user_for(:manager), Timesheet)).to forbid_action(:index)
        expect(policy).to forbid_actions(%i[show enter_hours])
      end

      %i[admin super_admin].each do |role|
        it "lets a#{'n' if role == :admin} #{role} see the period page and change anyone's entered hours, even once closed" do
          policy = described_class.new(user_for(role), closed(others))

          expect(described_class.new(user_for(role), Timesheet)).to permit_action(:index)
          expect(policy).to permit_actions(%i[show enter_hours])
          expect(policy.enter_hours_on?(Date.new(2026, 12, 23))).to be(true)
          expect(policy.enter_hours_on?(Date.new(2026, 12, 24))).to be(false)
        end
      end

      # Super admins are apart: nobody else sees their timesheets.
      %i[admin super_admin].each do |role|
        it "keeps a#{'n' if role == :admin} #{role} out of a super admin's timesheet" do
          expect(described_class.new(user_for(role), own_timesheet(user_for(:super_admin)))).to forbid_actions(%i[show enter_hours])
        end
      end
    end

    context "with the timesheet_transmission switch on" do
      before { FeatureSwitch.turn_on!(:timesheet_transmission) }

      it "lets a manager see the period page and change others' entered hours while open" do
        manager = user_for(:manager)

        expect(described_class.new(manager, Timesheet)).to permit_action(:index)
        expect(described_class.new(manager, others)).to permit_actions(%i[show enter_hours])
      end

      it "keeps a manager from changing others' entered hours once closed" do
        policy = described_class.new(user_for(:manager), closed(others))

        expect(policy).to permit_action(:show)
        expect(policy).to forbid_action(:enter_hours)
      end

      it "keeps a manager out of the super admin's timesheet" do
        expect(described_class.new(user_for(:manager), own_timesheet(user_for(:super_admin)))).to forbid_action(:show)
      end

      it "still keeps an employee off the period page and others' timesheets" do
        employee = user_for(:employee)

        expect(described_class.new(employee, Timesheet)).to forbid_action(:index)
        expect(described_class.new(employee, others)).to forbid_actions(%i[show enter_hours])
      end

      it "needs the timesheet switch too" do
        FeatureSwitch.turn_off!(:timesheet)

        expect(described_class.new(user_for(:manager), Timesheet)).to forbid_action(:index)
      end
    end
  end

  # The payroll CSV downloads (ENG-227): admins only, behind no switch.
  describe "download?" do
    it "lets admins and super admins download, switches off" do
      %i[admin super_admin].each do |role|
        expect(described_class.new(user_for(role), Timesheet)).to permit_action(:download)
      end
    end

    it "refuses managers and employees, switches on" do
      FeatureSwitch.turn_on!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_transmission)

      %i[employee manager].each do |role|
        expect(described_class.new(user_for(role), Timesheet)).to forbid_action(:download)
      end
    end
  end

  # Statuses (ENG-83): edits follow the status, and only admins move it on.
  describe "statuses" do
    before do
      travel_to Time.zone.local(2027, 1, 4, 9, 0) # the Monday after the first period
      FeatureSwitch.turn_on!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_transmission)
    end

    let(:owner) { create(:user) }

    def timesheet_in(status)
      build(:timesheet, user: owner, starts_on: period.starts_on, status: status)
    end

    it "lets the owner and a manager change entered hours only while Ouverte" do
      travel_to Time.zone.local(2026, 12, 23, 12, 0)

      [ owner, user_for(:manager) ].each do |user|
        expect(described_class.new(user, timesheet_in(:ouverte))).to permit_action(:enter_hours)
        %i[fermee verifiee transmise].each do |status|
          expect(described_class.new(user, timesheet_in(status))).to forbid_action(:enter_hours)
        end
      end
    end

    it "keeps the owner out once the Sunday after the period is over, even if the job hasn't closed it yet" do
      expect(described_class.new(owner, timesheet_in(:ouverte))).to forbid_action(:enter_hours)
    end

    %i[admin super_admin].each do |role|
      it "lets a#{'n' if role == :admin} #{role} change entered hours until Transmise, and nobody after" do
        user = user_for(role)

        %i[ouverte fermee verifiee].each do |status|
          expect(described_class.new(user, timesheet_in(status))).to permit_action(:enter_hours)
        end
        expect(described_class.new(user, timesheet_in(:transmise))).to forbid_action(:enter_hours)
      end

      it "gives a#{'n' if role == :admin} #{role} « Vérifier », « Rouvrir » and « Transmettre » where the status allows them" do
        user = user_for(role)

        expect(described_class.new(user, timesheet_in(:ouverte))).to forbid_actions(%i[verify reopen transmit])
        expect(described_class.new(user, timesheet_in(:fermee))).to permit_actions(%i[verify transmit])
        expect(described_class.new(user, timesheet_in(:fermee))).to forbid_action(:reopen)
        expect(described_class.new(user, timesheet_in(:verifiee))).to permit_actions(%i[reopen transmit])
        expect(described_class.new(user, timesheet_in(:verifiee))).to forbid_action(:verify)
        expect(described_class.new(user, timesheet_in(:transmise))).to forbid_actions(%i[verify reopen transmit])
        expect(described_class.new(user, Timesheet)).to permit_action(:transmit_period)
      end
    end

    it "gives nobody else « Vérifier », « Rouvrir » or « Transmettre », even on their own" do
      [ owner, user_for(:manager) ].each do |user|
        %i[fermee verifiee].each do |status|
          expect(described_class.new(user, timesheet_in(status))).to forbid_actions(%i[verify reopen transmit])
        end
        expect(described_class.new(user, Timesheet)).to forbid_action(:transmit_period)
      end
    end

    it "shows the status to everyone who sees the timesheet once timesheet_transmission is on" do
      expect(described_class.new(owner, timesheet_in(:fermee))).to permit_action(:show_status)
      expect(described_class.new(user_for(:manager), timesheet_in(:fermee))).to permit_action(:show_status)
    end

    it "shows the status only to admins and super admins while timesheet_transmission is off" do
      FeatureSwitch.turn_off!(:timesheet_transmission)

      expect(described_class.new(owner, timesheet_in(:ouverte))).to forbid_action(:show_status)
      expect(described_class.new(user_for(:admin), timesheet_in(:ouverte))).to permit_action(:show_status)
      admin = user_for(:super_admin)
      expect(described_class.new(admin, build(:timesheet, user: admin))).to permit_action(:show_status)
    end
  end

  describe "Scope" do
    let!(:employee) { create(:user) }
    let!(:manager) { create(:user, :manager) }
    let!(:boss) { create(:user, :super_admin) }
    let!(:employees) { create(:timesheet, user: employee) }
    let!(:managers) { create(:timesheet, user: manager) }
    let!(:bosses) { create(:timesheet, user: boss) }

    def resolve(user)
      described_class::Scope.new(user, Timesheet).resolve
    end

    it "gives employees only their own timesheets" do
      FeatureSwitch.turn_on!(:timesheet_transmission)

      expect(resolve(employee)).to contain_exactly(employees)
    end

    it "gives managers only their own while timesheet_transmission is off" do
      expect(resolve(manager)).to contain_exactly(managers)
    end

    it "gives managers everyone's but the super admin's once timesheet_transmission is on" do
      FeatureSwitch.turn_on!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_transmission)

      expect(resolve(manager)).to contain_exactly(employees, managers)
    end

    it "gives admins everyone's but the super admins', switches off" do
      admin = create(:user, :admin)
      admins = create(:timesheet, user: admin)

      expect(resolve(admin)).to contain_exactly(employees, managers, admins)
    end

    it "gives a super admin everyone's and their own, but not another super admin's" do
      create(:timesheet, user: create(:user, :super_admin))

      expect(resolve(boss)).to contain_exactly(employees, managers, bosses)
    end
  end

  describe "the hh:mm line under hours" do
    before { FeatureSwitch.turn_on!(:timesheet) }

    %i[employee manager].each do |role|
      it "is hidden from a#{'n' if role == :employee} #{role} while timesheet_hhmm is off, and theirs once it is on" do
        policy = described_class.new(user_for(role), Timesheet)

        expect(policy).to forbid_action(:show_hhmm)
        FeatureSwitch.turn_on!(:timesheet_hhmm)
        expect(policy).to permit_action(:show_hhmm)
      end
    end

    %i[admin super_admin].each do |role|
      it "is shown to a#{'n' if role == :admin} #{role} while timesheet_hhmm is off" do
        expect(described_class.new(user_for(role), Timesheet)).to permit_action(:show_hhmm)
      end
    end

    it "needs the timesheet itself" do
      FeatureSwitch.turn_off!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_hhmm)

      expect(described_class.new(user_for(:employee), Timesheet)).to forbid_action(:show_hhmm)
    end
  end

  describe "a super admin's change to a Transmise timesheet" do
    let(:owner) { create(:user) }

    def timesheet_in(status, user: owner)
      build(:timesheet, user: user, starts_on: period.starts_on, status: status)
    end

    it "lets a super admin change any Transmise timesheet, their own included, with every switch off" do
      super_admin = user_for(:super_admin)

      expect(described_class.new(super_admin, timesheet_in(:transmise))).to permit_action(:change_transmitted)
      expect(described_class.new(super_admin, timesheet_in(:transmise, user: super_admin))).to permit_action(:change_transmitted)
    end

    it "lets a super admin make it only once the timesheet is Transmise" do
      %i[ouverte fermee verifiee].each do |status|
        expect(described_class.new(user_for(:super_admin), timesheet_in(status))).to forbid_action(:change_transmitted)
      end
    end

    it "refuses it to everyone else, admins and the owner included, whatever the switches" do
      FeatureSwitch::NAMES.each { |name| FeatureSwitch.turn_on!(name) }

      [ owner, user_for(:manager), user_for(:admin) ].each do |user|
        expect(described_class.new(user, timesheet_in(:transmise))).to forbid_action(:change_transmitted)
      end
      admin = user_for(:admin)
      expect(described_class.new(admin, timesheet_in(:transmise, user: admin))).to forbid_action(:change_transmitted)
    end
  end

  # Hours corrections (ENG-228), behind `timesheet_corrections`.
  describe "hours corrections" do
    # Inside the first kept period: 20 Dec 2026 – 2 Jan 2027, its current one.
    before do
      travel_to Time.zone.local(2026, 12, 23, 12, 0)
      FeatureSwitch.turn_on!(:timesheet)
      FeatureSwitch.turn_on!(:timesheet_transmission)
    end

    let(:owner) { create(:user) }

    def timesheet_in(status, user: owner, starts_on: period.starts_on)
      build(:timesheet, user: user, starts_on: starts_on, status: status)
    end

    context "with the timesheet_corrections switch off" do
      it "keeps the owner and a manager from seeing or adding corrections" do
        [ owner, user_for(:manager) ].each do |user|
          expect(described_class.new(user, timesheet_in(:ouverte))).to forbid_actions(%i[show_corrections add_corrections])
        end
      end

      %i[admin super_admin].each do |role|
        it "still lets a#{'n' if role == :admin} #{role} see and add them, computed columns included" do
          policy = described_class.new(user_for(role), timesheet_in(:fermee))

          expect(policy).to permit_actions(%i[show_corrections add_corrections])
          expect(policy.correct_column?(:prive_present)).to be(true)
          expect(policy.correction_columns).to eq(Timesheet::COLUMNS)
        end
      end
    end

    context "with the timesheet_corrections switch on" do
      before { FeatureSwitch.turn_on!(:timesheet_corrections) }

      it "lets the owner and a manager add them on the current timesheet while Ouverte, in entered columns only" do
        [ owner, user_for(:manager) ].each do |user|
          policy = described_class.new(user, timesheet_in(:ouverte))

          expect(policy).to permit_actions(%i[show_corrections add_corrections])
          expect(policy.correct_column?(:ceg)).to be(true)
          expect(policy.correct_column?(:prive_present)).to be(false)
          expect(policy.correction_columns).to eq(Timesheet::ENTERED_COLUMNS)
        end
      end

      it "refuses the owner and a manager once it isn't Ouverte" do
        [ owner, user_for(:manager) ].each do |user|
          %i[fermee verifiee transmise].each do |status|
            policy = described_class.new(user, timesheet_in(status))

            expect(policy).to permit_action(:show_corrections)
            expect(policy).to forbid_action(:add_corrections)
          end
        end
      end

      it "refuses the owner on a timesheet that isn't the current one, even while Ouverte" do
        travel_to Time.zone.local(2027, 1, 3, 9, 0) # the Sunday after: the first period is still open

        expect(described_class.new(owner, timesheet_in(:ouverte))).to forbid_action(:add_corrections)
        expect(described_class.new(owner, timesheet_in(:ouverte, starts_on: Date.new(2027, 1, 3)))).to permit_action(:add_corrections)
      end

      it "keeps an employee off someone else's timesheet" do
        expect(described_class.new(user_for(:employee), timesheet_in(:ouverte))).to forbid_actions(%i[show_corrections add_corrections])
      end

      %i[admin super_admin].each do |role|
        it "lets a#{'n' if role == :admin} #{role} add them on any timesheet until Transmise" do
          user = user_for(role)

          %i[ouverte fermee verifiee].each do |status|
            expect(described_class.new(user, timesheet_in(status, starts_on: Date.new(2027, 1, 3)))).to permit_action(:add_corrections)
          end
        end
      end

      it "on a Transmise timesheet, lets only a super admin add them (their change after transmission)" do
        expect(described_class.new(user_for(:admin), timesheet_in(:transmise))).to forbid_action(:add_corrections)
        expect(described_class.new(user_for(:super_admin), timesheet_in(:transmise))).to permit_action(:add_corrections)
      end
    end
  end
end
