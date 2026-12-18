require "rails_helper"

RSpec.describe ConfirmationList do
  # The period 22 Nov – 5 Dec 2026.
  before { travel_to Time.zone.local(2026, 11, 26, 12, 0) }

  let(:period) { PayPeriod.containing(Date.new(2026, 11, 22)) }
  let(:trainer) { create(:user, first_name: "Zoé") }
  let(:service) { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 20, free_sessions: 0)) }

  def seance(time, user: trainer, **attrs)
    create(:session, fliip_service: service, user: user, **attrs).tap { |s| s.update_columns(occurred_at: time) }
  end

  def consultation(time, user: trainer, **attrs)
    create(:consultation, user: user, occurred_at: time, **attrs)
  end

  def group(time, size: 2, user: trainer)
    create(:semi_prive_group, size: size, trainer: user, occurred_at: time)
  end

  describe "#groups" do
    it "groups séances, semi-privé groups and consultations by trainer name, oldest first" do
      anna = create(:user, first_name: "Anna")
      late = seance(Time.zone.local(2026, 11, 25, 9, 0))
      meeting = consultation(Time.zone.local(2026, 11, 23, 9, 0))
      semi = group(Time.zone.local(2026, 11, 23, 9, 0), size: 3)
      annas = consultation(Time.zone.local(2026, 11, 24, 9, 0), user: anna)

      groups = described_class.new(period).groups

      expect(groups.map(&:first)).to eq([ anna, trainer ])
      expect(groups.last.last.first).to be_a(Timesheet::Group)
      expect(groups.last.last.first.sessions).to eq(semi.sessions.to_a)
      expect(groups.last.last.drop(1)).to eq([ meeting, late ])
      expect(groups.first.last).to eq([ annas ])
    end

    it "leaves out confirmed records and those outside the period" do
      seance(Time.zone.local(2026, 11, 23, 9, 0), confirmed: true)
      consultation(Time.zone.local(2026, 11, 21, 23, 59))
      seance(Time.zone.local(2026, 12, 6, 0, 0))

      expect(described_class.new(period)).to be_empty
    end

    it "lists a semi-privé group's séances one by one only outside a group" do
      alone = seance(Time.zone.local(2026, 11, 23, 9, 0))
      group(Time.zone.local(2026, 11, 23, 10, 0))

      expect(described_class.new(period).single_sessions).to eq([ alone ])
    end
  end

  describe "#earlier" do
    it "counts séances and consultations left in earlier periods, and the oldest one's period" do
      seance(Time.zone.local(2026, 11, 10, 9, 0))
      consultation(Time.zone.local(2026, 10, 30, 9, 0))
      seance(Time.zone.local(2026, 11, 12, 9, 0), confirmed: true)

      expect(described_class.new(period).earlier).to eq(count: 2, period: PayPeriod.containing(Date.new(2026, 10, 30)))
    end

    it "is nil when nothing earlier is left" do
      expect(described_class.new(period).earlier).to be_nil
    end
  end

  describe ".left_for" do
    it "counts a trainer's rows left in the period, a semi-privé group once" do
      seance(Time.zone.local(2026, 11, 23, 9, 0))
      group(Time.zone.local(2026, 11, 23, 10, 0), size: 3)
      consultation(Time.zone.local(2026, 11, 24, 9, 0))
      consultation(Time.zone.local(2026, 11, 24, 10, 0), confirmed: true)
      seance(Time.zone.local(2026, 11, 24, 11, 0), user: create(:user))

      expect(described_class.left_for(trainer, period)).to eq(3)
    end
  end
end
