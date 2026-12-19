require "rails_helper"

RSpec.describe TimesheetCorrectionPolicy, type: :policy do
  # Inside the first kept period: 20 Dec 2026 – 2 Jan 2027, its current one.
  before do
    travel_to Time.zone.local(2026, 12, 23, 12, 0)
    FeatureSwitch.turn_on!(:timesheet)
    FeatureSwitch.turn_on!(:timesheet_transmission)
    FeatureSwitch.turn_on!(:timesheet_corrections)
  end

  let(:owner) { create(:user) }
  let(:timesheet) { Timesheet.for(owner, PayPeriod.new(PayPeriod::FIRST_KEPT)) }

  def correction(column, on: timesheet)
    build(:timesheet_correction, timesheet: on, column: column)
  end

  it "lets the owner and a manager add and remove one in an entered column, not a computed one" do
    [ owner, user_for(:manager) ].each do |user|
      expect(described_class.new(user, correction("ceg"))).to permit_actions(%i[create destroy])
      expect(described_class.new(user, correction("prive_present"))).to forbid_actions(%i[create destroy])
    end
  end

  it "leaves a column that isn't one to the correction's own checks" do
    expect(described_class.new(owner, correction(""))).to permit_action(:create)
  end

  %i[admin super_admin].each do |role|
    it "lets a#{'n' if role == :admin} #{role} add and remove one in any column" do
      expect(described_class.new(user_for(role), correction("speciaux_absent"))).to permit_actions(%i[create destroy])
    end
  end

  it "refuses the owner and a manager once the timesheet isn't open" do
    timesheet.update_columns(status: Timesheet.statuses[:fermee])

    [ owner, user_for(:manager) ].each do |user|
      expect(described_class.new(user, correction("ceg"))).to forbid_actions(%i[create destroy])
    end
    expect(described_class.new(user_for(:admin), correction("ceg"))).to permit_actions(%i[create destroy])
  end

  it "refuses the owner and a manager while timesheet_corrections is off, not an admin" do
    FeatureSwitch.turn_off!(:timesheet_corrections)

    [ owner, user_for(:manager) ].each do |user|
      expect(described_class.new(user, correction("ceg"))).to forbid_actions(%i[create destroy])
    end
    expect(described_class.new(user_for(:admin), correction("ceg"))).to permit_actions(%i[create destroy])
  end

  it "permits the column, hours, day worked and note" do
    expect(described_class.new(owner, correction("ceg")).permitted_attributes).to eq(%i[column hours worked_on note])
  end

  describe "an automatic correction" do
    # Paid on the second period's timesheet, the first one Transmise.
    before { travel_to Time.zone.local(2027, 1, 5, 17, 0) }

    let(:current) { Timesheet.for(owner, PayPeriod.new(PayPeriod::FIRST_KEPT + PayPeriod::LENGTH)) }
    let(:automatic) { create(:timesheet_correction, :automatic, timesheet: current) }

    it "lets admins and super admins remove it, not the owner or a manager" do
      expect(described_class.new(user_for(:admin), automatic)).to permit_action(:destroy)
      expect(described_class.new(user_for(:super_admin), automatic)).to permit_action(:destroy)
      expect(described_class.new(owner, automatic)).to forbid_action(:destroy)
      expect(described_class.new(user_for(:manager), automatic)).to forbid_action(:destroy)
    end

    it "lets only a super admin remove it once its timesheet is Transmise" do
      current.update_columns(status: Timesheet.statuses[:transmise])

      expect(described_class.new(user_for(:admin), automatic)).to forbid_action(:destroy)
      expect(described_class.new(user_for(:super_admin), automatic)).to permit_action(:destroy)
    end
  end
end
