require "rails_helper"

RSpec.describe Timesheet do
  # Inside the first kept period: 20 Dec 2026 – 2 Jan 2027.
  before { travel_to Time.zone.local(2026, 12, 23, 12, 0) }

  let(:trainer) { create(:user) }
  let(:period) { PayPeriod.new(Date.new(2026, 12, 20)) }
  let(:timesheet) { described_class.for(trainer, period) }

  def service_in(category)
    definition = create(:service_definition, paid_sessions: 20, free_sessions: 5, pay_category: category)
    create(:fliip_service, service_definition: definition, service_id: definition.service_id)
  end

  let(:prive) { service_in(:entrainement_prive) }
  let(:semi) { service_in(:semi_prive) }
  let(:speciaux) { service_in(:services_speciaux) }

  # One séance at a time: semi-privé ones as logged before groups (ENG-181),
  # outside any group.
  def seance(service, time, **attrs)
    create(:session, fliip_service: service, user: trainer, semi_prive_group_required: false, **attrs)
      .tap { |s| s.update_columns(occurred_at: time) }
  end

  def consultation(time, **attrs)
    create(:consultation, user: trainer, occurred_at: time, **attrs)
  end

  def day(date)
    timesheet.days.find { |d| d.date == date }
  end

  describe ".for" do
    it "creates the timesheet once per staff member and period" do
      first = described_class.for(trainer, period)

      expect(described_class.for(trainer, period)).to eq(first)
      expect(described_class.where(user: trainer).count).to eq(1)
    end
  end

  describe "validations" do
    it "refuses a period before 20 December 2026" do
      expect(build(:timesheet, starts_on: Date.new(2026, 12, 6))).not_to be_valid
    end

    it "refuses a day that doesn't start a period" do
      expect(build(:timesheet, starts_on: Date.new(2026, 12, 21))).not_to be_valid
    end
  end

  describe "#days" do
    it "has the 14 days of the period, Sunday to Saturday" do
      expect(timesheet.days.map(&:date)).to eq((Date.new(2026, 12, 20)..Date.new(2027, 1, 2)).to_a)
    end

    it "counts each séance's duration in its pay category, Présent or Absent by presence" do
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      seance(prive, Time.zone.local(2026, 12, 21, 10, 0), duration: 0.5)
      seance(semi, Time.zone.local(2026, 12, 21, 11, 0))
      seance(speciaux, Time.zone.local(2026, 12, 21, 12, 0), duration: 0.5)

      hours = day(Date.new(2026, 12, 21)).hours

      expect(hours[:prive_present]).to eq(1.5)
      expect(hours[:semi_present]).to eq(1.0)
      expect(hours[:speciaux_present]).to eq(0.5)
      expect(hours.total).to eq(3.0)
    end

    it "counts absences and -24h both as Absent" do
      absence = seance(semi, Time.zone.local(2026, 12, 22, 9, 0), present: false)
      moins24 = seance(semi, Time.zone.local(2026, 12, 22, 10, 0), duration: 0.5)
      moins24.update_columns(present: false, session_type: "paid")

      hours = day(Date.new(2026, 12, 22)).hours

      expect([ absence.reload.outcome, moins24.reload.outcome ]).to eq(%i[absence moins24])
      expect(hours[:semi_absent]).to eq(1.5)
      expect(hours[:semi_present]).to eq(0.0)
    end

    it "counts each consultation as 1 h of Entraînement privé, Présent or Absent by the prospect's presence" do
      consultation(Time.zone.local(2026, 12, 22, 9, 0), present: true)
      consultation(Time.zone.local(2026, 12, 22, 10, 0), present: false)
      seance(prive, Time.zone.local(2026, 12, 22, 11, 0), duration: 0.5)

      hours = day(Date.new(2026, 12, 22)).hours

      expect(hours[:prive_present]).to eq(1.5)
      expect(hours[:prive_absent]).to eq(1.0)
    end

    it "counts semi-privé séances logged outside a group one by one" do
      seance(semi, Time.zone.local(2026, 12, 22, 9, 0))
      seance(service_in(:semi_prive), Time.zone.local(2026, 12, 22, 9, 0))

      expect(day(Date.new(2026, 12, 22)).hours[:semi_present]).to eq(2.0)
    end

    it "counts a semi-privé group once, at its duration, under Semi-privé Présent" do
      create(:semi_prive_group, size: 3, trainer: trainer, occurred_at: Time.zone.local(2026, 12, 22, 9, 0))
      seance(semi, Time.zone.local(2026, 12, 22, 11, 0), duration: 0.5)

      hours = day(Date.new(2026, 12, 22)).hours

      expect(hours[:semi_present]).to eq(1.5)
      expect(hours.total).to eq(1.5)
    end

    it "counts an absent semi-privé group once under Semi-privé Absent" do
      create(:semi_prive_group, size: 4, trainer: trainer, occurred_at: Time.zone.local(2026, 12, 22, 9, 0), present: false)

      hours = day(Date.new(2026, 12, 22)).hours

      expect(hours[:semi_absent]).to eq(1.0)
      expect(hours[:semi_present]).to eq(0.0)
    end

    it "carries a group counted once into the week and period totals" do
      create(:semi_prive_group, size: 2, trainer: trainer, occurred_at: Time.zone.local(2026, 12, 21, 9, 0))
      create(:semi_prive_group, size: 3, trainer: trainer, occurred_at: Time.zone.local(2026, 12, 29, 9, 0), present: false)

      expect(timesheet.weeks.map { |week| week.hours.total }).to eq([ 1.0, 1.0 ])
      expect(timesheet.hours.by_category[:semi_prive]).to eq(2.0)
    end

    it "lists a semi-privé group as one line with its clients" do
      group = create(:semi_prive_group, size: 3, trainer: trainer, occurred_at: Time.zone.local(2026, 12, 22, 9, 0))
      alone = seance(semi, Time.zone.local(2026, 12, 22, 9, 0))
      meeting = consultation(Time.zone.local(2026, 12, 22, 10, 0))

      tuesday = day(Date.new(2026, 12, 22))
      line = tuesday.items.first

      expect(tuesday.items.size).to eq(3)
      expect(line.sessions).to eq(group.sessions.to_a)
      expect(tuesday.items.drop(1)).to eq([ alone, meeting ])
      expect(tuesday.unconfirmed_count).to eq(5)
    end

    it "counts days in Eastern time" do
      seance(prive, Time.zone.local(2026, 12, 21, 23, 30))
      seance(prive, Time.zone.local(2026, 12, 22, 0, 0))

      expect(day(Date.new(2026, 12, 21)).hours.total).to eq(1.0)
      expect(day(Date.new(2026, 12, 22)).hours.total).to eq(1.0)
    end

    it "leaves out other staff members' séances and those outside the period" do
      create(:session, fliip_service: prive, user: create(:user)).update_columns(occurred_at: Time.zone.local(2026, 12, 21, 9, 0))
      seance(prive, Time.zone.local(2026, 12, 19, 23, 59))
      seance(prive, Time.zone.local(2027, 1, 3, 0, 0))

      expect(timesheet.hours.total).to eq(0.0)
    end

    it "keeps the entered columns at 0 for now" do
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))

      expect(Timesheet::ENTERED_COLUMNS.map { |column| timesheet.hours[column] }).to all(eq(0.0))
    end

    it "lists the day's séances and consultations, counting the unconfirmed ones" do
      confirmed = seance(prive, Time.zone.local(2026, 12, 21, 9, 0), confirmed: true)
      unconfirmed = seance(prive, Time.zone.local(2026, 12, 21, 10, 0))
      meeting = consultation(Time.zone.local(2026, 12, 21, 9, 30))

      monday = day(Date.new(2026, 12, 21))

      expect(monday.sessions).to eq([ confirmed, unconfirmed ])
      expect(monday.consultations).to eq([ meeting ])
      expect(monday.unconfirmed_count).to eq(2)
      expect(monday.items).to eq([ confirmed, meeting, unconfirmed ])
      expect(day(Date.new(2026, 12, 22)).items?).to be(false)
    end
  end

  describe "totals" do
    it "subtotals days 1–7 and 8–14 and totals the period" do
      seance(prive, Time.zone.local(2026, 12, 20, 9, 0))
      seance(semi, Time.zone.local(2026, 12, 26, 9, 0), duration: 0.5)
      seance(speciaux, Time.zone.local(2026, 12, 27, 9, 0))
      consultation(Time.zone.local(2027, 1, 2, 18, 0), present: false)

      week1, week2 = timesheet.weeks

      expect(week1.days.map(&:date)).to eq((Date.new(2026, 12, 20)..Date.new(2026, 12, 26)).to_a)
      expect(week1.hours.total).to eq(1.5)
      expect(week1.hours[:semi_present]).to eq(0.5)
      expect(week2.hours.total).to eq(2.0)
      expect(week2.hours[:prive_absent]).to eq(1.0)
      expect(timesheet.hours.total).to eq(3.5)
      expect(timesheet.unconfirmed_count).to eq(4)
    end
  end

  describe "pay category totals" do
    it "adds each category's columns, week by week and for the period" do
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      seance(prive, Time.zone.local(2026, 12, 21, 10, 0), present: false)
      seance(semi, Time.zone.local(2026, 12, 22, 9, 0), duration: 0.5)
      seance(speciaux, Time.zone.local(2026, 12, 28, 9, 0))
      consultation(Time.zone.local(2026, 12, 29, 9, 0))

      week1, week2 = timesheet.weeks

      expect(week1.hours.by_category).to eq(admin: 0.0, ceg: 0.0, comptoir: 0.0,
                                            entrainement_prive: 2.0, semi_prive: 0.5, services_speciaux: 0.0)
      expect(week2.hours.by_category).to include(entrainement_prive: 1.0, services_speciaux: 1.0)
      expect(timesheet.hours.by_category).to include(entrainement_prive: 3.0, semi_prive: 0.5, services_speciaux: 1.0)
    end
  end

  describe "periods" do
    it "opens on the first kept period while today is before it" do
      travel_to Time.zone.local(2026, 12, 12, 12, 0)

      expect(described_class.default_period.starts_on).to eq(Date.new(2026, 12, 20))
      expect(described_class.periods.map(&:starts_on)).to eq([ Date.new(2026, 12, 20) ])
    end

    it "opens on the current period, and lists it first back to the first kept one" do
      travel_to Time.zone.local(2027, 1, 20, 12, 0)

      expect(described_class.default_period.starts_on).to eq(Date.new(2027, 1, 17))
      expect(described_class.periods.map(&:starts_on)).to eq([ Date.new(2027, 1, 17), Date.new(2027, 1, 3), Date.new(2026, 12, 20) ])
    end

    it "keeps a requested period between the first kept one and the current one" do
      travel_to Time.zone.local(2027, 1, 20, 12, 0)

      expect(described_class.period_from_param("2027-01-05").starts_on).to eq(Date.new(2027, 1, 3))
      expect(described_class.period_from_param("2026-11-08").starts_on).to eq(Date.new(2026, 12, 20))
      expect(described_class.period_from_param("2027-03-01").starts_on).to eq(Date.new(2027, 1, 17))
      expect(described_class.period_from_param("n'importe quoi").starts_on).to eq(Date.new(2027, 1, 17))
      expect(described_class.period_from_param(nil).starts_on).to eq(Date.new(2027, 1, 17))
    end

    it "stops the previous period at 20 December 2026 and the next at the current one" do
      travel_to Time.zone.local(2027, 1, 5, 12, 0)
      first = described_class.for(trainer, PayPeriod.new(Date.new(2026, 12, 20)))
      current = described_class.for(trainer, PayPeriod.new(Date.new(2027, 1, 3)))

      expect(first.previous_period).to be_nil
      expect(first.next_period.starts_on).to eq(Date.new(2027, 1, 3))
      expect(current.previous_period.starts_on).to eq(Date.new(2026, 12, 20))
      expect(current.next_period).to be_nil
    end
  end
end
