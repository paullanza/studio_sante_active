require "rails_helper"

RSpec.describe BookingPolicy, type: :policy do
  %i[employee manager admin super_admin].each do |role|
    it "opens the booking page and the semi-privé client rows to a #{role} with the timesheet switch on" do
      FeatureSwitch.turn_on!(:timesheet)
      expect(described_class.new(user_for(role), :booking)).to permit_only_actions(%i[new member])
    end
  end

  context "with the timesheet switch off" do
    %i[employee manager].each do |role|
      it "opens only the booking page to a #{role}" do
        expect(described_class.new(user_for(role), :booking)).to permit_only_actions(%i[new])
      end
    end

    %i[admin super_admin].each do |role|
      it "keeps the semi-privé client rows for a#{'n' if role == :admin} #{role}" do
        expect(described_class.new(user_for(role), :booking)).to permit_only_actions(%i[new member])
      end
    end
  end

  it "denies it to a guest" do
    expect(described_class.new(nil, :booking)).to forbid_all_actions
  end
end
