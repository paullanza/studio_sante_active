require "rails_helper"

# Thin: the rules are Timesheet's (spec/models/timesheet_spec.rb « statuses »).
# This checks the job closes and transmits at the right times, catches up,
# and does nothing while `timesheet_transmission` is off.
RSpec.describe TimesheetStatusJob, type: :job do
  let(:period) { PayPeriod.new(PayPeriod::FIRST_KEPT) } # 20 Dec 2026 – 2 Jan 2027
  let(:staff) { create(:user) }
  let!(:timesheet) do
    travel_to(Time.zone.local(2026, 12, 21, 9, 0)) { Timesheet.for(staff, period) }
  end

  context "with the timesheet_transmission switch on" do
    before { FeatureSwitch.turn_on!(:timesheet_transmission) }

    it "leaves an Ouverte timesheet alone until Monday 00:00" do
      travel_to(Time.zone.local(2027, 1, 3, 23, 59)) { described_class.perform_now }

      expect(timesheet.reload.status).to eq("ouverte")
    end

    it "closes it from Monday 00:00, and creates and closes one for staff who never opened theirs" do
      newcomer = create(:user, created_at: Time.zone.local(2026, 12, 1))

      travel_to(Time.zone.local(2027, 1, 4, 0, 1)) { described_class.perform_now }

      expect(timesheet.reload.status).to eq("fermee")
      expect(Timesheet.find_by!(user: newcomer, starts_on: period.starts_on).status).to eq("fermee")
    end

    it "transmits from Tuesday 16:00, not before" do
      travel_to(Time.zone.local(2027, 1, 5, 15, 59)) { described_class.perform_now }
      expect(timesheet.reload.status).to eq("fermee")

      travel_to(Time.zone.local(2027, 1, 5, 16, 1)) { described_class.perform_now }
      expect(timesheet.reload.status).to eq("transmise")
    end

    it "catches up after missed runs, and a second run changes nothing" do
      travel_to(Time.zone.local(2027, 1, 6, 10, 0)) do
        described_class.perform_now
        described_class.perform_now
      end

      expect(timesheet.reload.status).to eq("transmise")
      expect(timesheet.log_entries.map { |e| [ e.before, e.after, e.author ] })
        .to contain_exactly([ "ouverte", "fermee", nil ], [ "fermee", "transmise", nil ])
    end
  end

  context "with the timesheet_transmission switch off" do
    it "does nothing, even long after the deadlines" do
      travel_to(Time.zone.local(2027, 2, 1, 12, 0)) { described_class.perform_now }

      expect(timesheet.reload.status).to eq("ouverte")
      expect(TimesheetLogEntry.count).to eq(0)
    end
  end
end
