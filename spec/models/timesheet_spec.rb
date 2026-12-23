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

    it "counts a 90-minute séance as 1 h 30" do
      definition = create(:service_definition, :ninety_minutes)
      ninety = create(:fliip_service, service_definition: definition, service_id: definition.service_id)
      seance(ninety, Time.zone.local(2026, 12, 21, 9, 0), duration: 1.5)

      expect(day(Date.new(2026, 12, 21)).hours[:speciaux_present]).to eq(1.5)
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

    it "counts a consultation as 1 h of Entraînement privé by default, Présent or Absent by the prospect's presence" do
      consultation(Time.zone.local(2026, 12, 22, 9, 0), present: true)
      consultation(Time.zone.local(2026, 12, 22, 10, 0), present: false)
      seance(prive, Time.zone.local(2026, 12, 22, 11, 0), duration: 0.5)

      hours = day(Date.new(2026, 12, 22)).hours

      expect(hours[:prive_present]).to eq(1.5)
      expect(hours[:prive_absent]).to eq(1.0)
    end

    it "counts a 30-minute consultation as 0.5 h" do
      consultation(Time.zone.local(2026, 12, 22, 9, 0), present: true, duration: 0.5)
      consultation(Time.zone.local(2026, 12, 22, 10, 0), present: false, duration: 0.5)

      hours = day(Date.new(2026, 12, 22)).hours

      expect([ hours[:prive_present], hours[:prive_absent] ]).to eq([ 0.5, 0.5 ])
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

    it "lists the day's séances and consultations, confirmed or not" do
      confirmed = seance(prive, Time.zone.local(2026, 12, 21, 9, 0), confirmed: true)
      unconfirmed = seance(prive, Time.zone.local(2026, 12, 21, 10, 0))
      meeting = consultation(Time.zone.local(2026, 12, 21, 9, 30))

      monday = day(Date.new(2026, 12, 21))

      expect(monday.sessions).to eq([ confirmed, unconfirmed ])
      expect(monday.consultations).to eq([ meeting ])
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

  describe "#payroll_weeks" do
    it "gives each week's hours, week 1 first, adding up to the period's" do
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      seance(speciaux, Time.zone.local(2026, 12, 28, 9, 0))
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 22), column: :ceg, hours: "1,5")

      week1, week2 = timesheet.payroll_weeks

      expect(week1.by_category).to include(entrainement_prive: 1.0, ceg: 1.5)
      expect(week2.by_category).to include(services_speciaux: 1.0, ceg: 0.0)
      expect(Timesheet::Hours.sum(timesheet.payroll_weeks).total).to eq(timesheet.hours.total)
    end
  end

  # Hours corrections (ENG-228): paid on this timesheet, outside its days.
  describe "hours corrections" do
    def correct(column, hours, worked_on: Date.new(2026, 12, 10))
      create(:timesheet_correction, timesheet: timesheet, column: column, hours: hours, worked_on: worked_on)
    end

    before do
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      seance(speciaux, Time.zone.local(2026, 12, 28, 9, 0))
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 22), column: :ceg, hours: "1")
      correct("ceg", "1,5")
      correct("prive_present", "-0,5", worked_on: Date.new(2026, 12, 19))
      correct("prive_present", "2")
    end

    it "adds them up by column, apart from the days and weeks" do
      expect(timesheet.corrections_hours[:ceg]).to eq(1.5)
      expect(timesheet.corrections_hours[:prive_present]).to eq(1.5)
      expect(timesheet.corrections_hours.total).to eq(3.0)
      expect(timesheet.weeks.sum { |week| week.hours.total }).to eq(3.0)
    end

    it "counts them in the period total and the pay category totals" do
      expect(timesheet.hours.total).to eq(6.0)
      expect(timesheet.hours.by_category).to include(ceg: 2.5, entrainement_prive: 2.5, services_speciaux: 1.0)
    end

    it "puts them in week 1 of the payroll weeks, which still add up to the period" do
      week1, week2 = timesheet.payroll_weeks

      expect(week1.by_category).to include(ceg: 2.5, entrainement_prive: 2.5)
      expect(week2.by_category).to include(ceg: 0.0, entrainement_prive: 0.0, services_speciaux: 1.0)
      expect(Timesheet::Hours.sum(timesheet.payroll_weeks).total).to eq(timesheet.hours.total)
    end

    it "lists them oldest day worked first" do
      expect(timesheet.corrections_list.map(&:worked_on)).to eq([ Date.new(2026, 12, 10), Date.new(2026, 12, 10), Date.new(2026, 12, 19) ])
    end

    it "loads their authors, except for pages that read only the hours" do
      expect(described_class.find(timesheet.id).corrections_list.map { |c| c.association(:author).loaded? }.uniq).to eq([ true ])
      expect(described_class.find(timesheet.id).totals_only!.corrections_list.map { |c| c.association(:author).loaded? }.uniq).to eq([ false ])
    end

    it "keeps them on top of the saved figures once Transmise" do
      timesheet.close!(now: timesheet.closes_at)
      timesheet.transmit!(by: create(:user, :admin))

      expect(described_class.find(timesheet.id).hours.total).to eq(6.0)
    end
  end

  # Where the owner and managers add hours corrections (TimesheetPolicy).
  describe "#current?" do
    it "is the timesheet for the period holding today, or the first kept one before it" do
      expect(timesheet).to be_current
      travel_to Time.zone.local(2027, 1, 3, 9, 0)
      expect(described_class.find(timesheet.id)).not_to be_current
      expect(described_class.for(trainer, PayPeriod.new(Date.new(2027, 1, 3)))).to be_current
    end
  end

  # The lock for the owner and managers (TimesheetPolicy, TimesheetNotePolicy).
  describe "#open?" do
    it "stays open until the end of the Sunday after the period, Eastern time" do
      expect(timesheet.open?(now: Time.zone.local(2027, 1, 3, 23, 59, 59))).to be(true)
      expect(timesheet.open?(now: Time.zone.local(2027, 1, 4, 0, 0, 0))).to be(false)
    end

    it "follows the status: only an Ouverte timesheet is open" do
      travel_to Time.zone.local(2027, 1, 4, 1, 0)
      timesheet.close!

      expect(timesheet.open?(now: Time.zone.local(2027, 1, 3, 12, 0))).to be(false)
    end
  end

  # ENG-83: Ouverte → Fermée → Vérifiée ⇄ Fermée → Transmise, each logged.
  describe "statuses" do
    let(:admin) { create(:user, :admin) }
    let(:monday) { Time.zone.local(2027, 1, 4, 0, 0) }
    let(:tuesday_four) { Time.zone.local(2027, 1, 5, 16, 0) }

    def log
      timesheet.log_entries.order(:id).map { |e| [ e.before, e.after, e.author ] }
    end

    it "starts Ouverte" do
      expect(timesheet.status).to eq("ouverte")
      expect(timesheet.status_label).to eq("Ouverte")
    end

    it "closes on its own from Monday 00:00 after the period, Eastern time, not before" do
      expect(timesheet.close!(now: monday - 1.second)).to be(false)
      expect(timesheet.reload).to be_ouverte

      expect(timesheet.close!(now: monday)).to be(true)
      expect(timesheet.reload).to be_fermee
      expect(log).to eq([ [ "ouverte", "fermee", nil ] ])
    end

    it "lets an admin verify a Fermée timesheet and reopen it, logged with who" do
      timesheet.close!(now: monday)

      expect(timesheet.verify!(by: admin)).to be(true)
      expect(timesheet.reload).to be_verifiee
      expect(timesheet.reopen!(by: admin)).to be(true)
      expect(timesheet.reload).to be_fermee
      expect(log).to eq([ [ "ouverte", "fermee", nil ], [ "fermee", "verifiee", admin ], [ "verifiee", "fermee", admin ] ])
    end

    it "lets an admin transmit a Fermée or a Vérifiée timesheet before the deadline" do
      travel_to monday + 9.hours
      timesheet.close!
      other = described_class.for(create(:user), period).tap { |t| t.close! && t.verify!(by: admin) }

      expect(timesheet.transmit!(by: admin)).to be(true)
      expect(other.transmit!(by: admin)).to be(true)
      expect([ timesheet.reload.status, other.reload.status ]).to eq(%w[transmise transmise])
      expect(timesheet.transmitted_at).to eq(Time.current)
      expect(log.last).to eq([ "fermee", "transmise", admin ])
    end

    it "transmits on its own from Tuesday 16:00, closing an Ouverte one first" do
      expect(timesheet.transmit!(now: tuesday_four - 1.second)).to be(false)
      expect(timesheet.reload).to be_ouverte

      expect(timesheet.transmit!(now: tuesday_four)).to be(true)
      expect(timesheet.reload).to be_transmise
      expect(log).to eq([ [ "ouverte", "fermee", nil ], [ "fermee", "transmise", nil ] ])
    end

    it "refuses every other change, and nothing leaves Transmise" do
      expect(timesheet.verify!(by: admin)).to be(false)
      expect(timesheet.reopen!(by: admin)).to be(false)
      expect(timesheet.transmit!(by: admin)).to be(false)

      timesheet.close!(now: monday)
      expect(timesheet.reopen!(by: admin)).to be(false)
      expect(timesheet.close!(now: monday)).to be(false)

      timesheet.transmit!(by: admin)
      %i[verify! reopen! transmit!].each { |change| expect(timesheet.public_send(change, by: admin)).to be(false) }
      expect(timesheet.close!(now: monday + 1.week)).to be(false)
      expect(timesheet.transmit!(now: tuesday_four + 1.week)).to be(false)
      expect(timesheet.reload).to be_transmise
      expect(timesheet.log_entries.count).to eq(2)
    end

    it "refuses a change when the status moved on since it was read" do
      timesheet.close!(now: monday)
      stale = described_class.find(timesheet.id)
      timesheet.transmit!(by: admin)

      expect(stale.verify!(by: admin)).to be(false)
      expect(timesheet.reload).to be_transmise
    end

    it "refuses an unknown status" do
      expect { timesheet.status = "payee" }.not_to raise_error
      expect(timesheet).not_to be_valid
    end
  end

  # ADR 0004: Transmise freezes the computed hours.
  describe "saved figures" do
    let(:admin) { create(:user, :admin) }

    it "saves the computed hours per day and column at Transmise, and shows them afterwards even if séances change" do
      late_session = seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      seance(speciaux, Time.zone.local(2026, 12, 22, 10, 0), present: false, session_type: "free")
      consultation(Time.zone.local(2026, 12, 21, 11, 0))
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 21), column: :admin, hours: "2")

      travel_to Time.zone.local(2027, 1, 4, 9, 0)
      timesheet.close!
      timesheet.transmit!(by: admin)

      expect(timesheet.saved_figures.order(:worked_on, :column).map { |f| [ f.worked_on, f.column, f.hours.to_f ] }).to eq([
        [ Date.new(2026, 12, 21), "prive_present", 2.0 ],
        [ Date.new(2026, 12, 22), "speciaux_absent", 1.0 ]
      ])

      late_session.destroy!
      seance(semi, Time.zone.local(2026, 12, 23, 9, 0))
      fresh = described_class.find(timesheet.id)

      expect(fresh.days.find { |d| d.date == Date.new(2026, 12, 21) }.hours[:prive_present]).to eq(2.0)
      expect(fresh.days.find { |d| d.date == Date.new(2026, 12, 23) }.hours[:semi_present]).to eq(0.0)
      expect(fresh.hours.total).to eq(5.0)
      expect(fresh.hours[:admin]).to eq(2.0)
    end

    it "follows the séances until Transmise" do
      timesheet.hours
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))

      expect(described_class.find(timesheet.id).hours[:prive_present]).to eq(1.0)
      expect(timesheet.saved_figures).to be_empty
    end
  end

  describe "the job's sweeps" do
    let!(:never_opened) { create(:user, created_at: Time.zone.local(2026, 12, 1)) }

    before { timesheet }

    it "closes due timesheets and creates them for staff who never opened theirs" do
      expect(described_class.close_due!(now: Time.zone.local(2027, 1, 3, 23, 0))).to eq(0)

      described_class.close_due!(now: Time.zone.local(2027, 1, 4, 0, 30))

      expect(described_class.where(starts_on: period.starts_on).pluck(:user_id, :status))
        .to include([ trainer.id, "fermee" ], [ never_opened.id, "fermee" ])
      expect(described_class.where(starts_on: period.next.starts_on)).to be_empty
    end

    it "transmits everything not yet Transmise once Tuesday 16:00 has passed, and is idempotent" do
      described_class.close_due!(now: Time.zone.local(2027, 1, 4, 0, 30))
      expect(described_class.transmit_due!(now: Time.zone.local(2027, 1, 5, 15, 0))).to eq(0)

      expect(described_class.transmit_due!(now: Time.zone.local(2027, 1, 5, 16, 30))).to eq(2)
      expect(described_class.transmit_due!(now: Time.zone.local(2027, 1, 5, 17, 30))).to eq(0)
      expect(described_class.where(starts_on: period.starts_on).pluck(:status).uniq).to eq(%w[transmise])
    end
  end

  describe ".oldest_not_transmitted_period" do
    before { travel_to Time.zone.local(2027, 1, 20, 12, 0) } # the third period

    it "is the oldest period with a timesheet not yet Transmise" do
      timesheet
      described_class.for(trainer, PayPeriod.new(Date.new(2027, 1, 3))).update_columns(status: described_class.statuses[:transmise])
      described_class.for(create(:user), PayPeriod.new(Date.new(2027, 1, 3)))
      expect(described_class.oldest_not_transmitted_period.starts_on).to eq(Date.new(2026, 12, 20))

      timesheet.update_columns(status: described_class.statuses[:transmise])
      expect(described_class.oldest_not_transmitted_period.starts_on).to eq(Date.new(2027, 1, 3))
    end

    it "is the default period while there are no timesheets" do
      expect(described_class.oldest_not_transmitted_period.starts_on).to eq(Date.new(2027, 1, 17))
    end

    it "is the default period once every period is Transmise" do
      [ Date.new(2026, 12, 20), Date.new(2027, 1, 3), Date.new(2027, 1, 17) ].each do |starts_on|
        described_class.for(trainer, PayPeriod.new(starts_on)).update_columns(status: described_class.statuses[:transmise])
      end

      expect(described_class.oldest_not_transmitted_period.starts_on).to eq(Date.new(2027, 1, 17))
    end
  end

  describe "#notes_on" do
    it "lists a day's notes oldest first, and only that day's" do
      first = create(:timesheet_note, timesheet: timesheet, day: Date.new(2026, 12, 21), body: "Premier")
      travel 1.hour
      second = create(:timesheet_note, timesheet: timesheet, day: Date.new(2026, 12, 21), body: "Second")
      create(:timesheet_note, timesheet: timesheet, day: Date.new(2026, 12, 22))

      expect(timesheet.notes_on(Date.new(2026, 12, 21))).to eq([ first, second ])
      expect(timesheet.notes_on(Date.new(2026, 12, 23))).to eq([])
    end
  end

  describe "entered hours" do
    def enter(date, column, hours)
      timesheet.enter_hours(worked_on: date, column: column, hours: hours)
    end

    it "adds them to the day, the weeks, the period and their pay categories" do
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      enter(Date.new(2026, 12, 21), :admin, "1,1")
      enter(Date.new(2026, 12, 21), :dossiers, "0.25")
      enter(Date.new(2026, 12, 22), :ceg, "2")
      enter(Date.new(2026, 12, 23), :comptoir, "3,5")

      monday = day(Date.new(2026, 12, 21))
      week1 = timesheet.weeks.first

      expect(monday.hours[:admin]).to eq(1.1)
      expect(monday.hours[:dossiers]).to eq(0.25)
      expect(monday.hours.total).to eq(2.35)
      expect(week1.hours.by_category).to include(admin: 1.1, ceg: 2.0, comptoir: 3.5, entrainement_prive: 1.25)
      expect(timesheet.hours.total).to be_within(0.001).of(7.85)
    end

    it "replaces a cell's hours, and clears it when blank or 0" do
      enter(Date.new(2026, 12, 21), :admin, "1")
      enter(Date.new(2026, 12, 21), :admin, "2,5")
      expect(day(Date.new(2026, 12, 21)).hours[:admin]).to eq(2.5)

      enter(Date.new(2026, 12, 21), :admin, "")
      enter(Date.new(2026, 12, 22), :ceg, "1")
      enter(Date.new(2026, 12, 22), :ceg, "0")

      expect(timesheet.entries.count).to eq(0)
      expect(timesheet.hours.total).to eq(0)
    end

    it "takes today but no day after it" do
      expect(enter(Date.new(2026, 12, 23), :admin, "1").errors).to be_empty

      refused = enter(Date.new(2026, 12, 24), :admin, "1")

      expect(refused.errors[:worked_on]).to eq([ "ne peut pas être après aujourd'hui" ])
      expect(timesheet.hours.total).to eq(1.0)
    end

    it "refuses a day outside the period and a column that isn't entered" do
      expect(enter(Date.new(2026, 12, 19), :admin, "1").errors[:worked_on]).to eq([ "doit être dans la période de la feuille de temps" ])
      expect(enter(Date.new(2026, 12, 21), :prive_present, "1").errors[:column]).to be_present
      expect(timesheet.entries.count).to eq(0)
    end

    it "refuses negative hours, more than two decimals, text and more than 24 h, in French" do
      format_error = "doit être un nombre positif avec au plus deux décimales (ex. 1,25)"

      expect(enter(Date.new(2026, 12, 21), :admin, "-1").errors[:hours]).to eq([ format_error ])
      expect(enter(Date.new(2026, 12, 21), :admin, "1,125").errors[:hours]).to eq([ format_error ])
      expect(enter(Date.new(2026, 12, 21), :admin, "deux").errors[:hours]).to eq([ format_error ])
      expect(enter(Date.new(2026, 12, 21), :admin, "24,5").errors[:hours]).to eq([ "ne peut pas dépasser 24 h par jour" ])
      expect(timesheet.entries.count).to eq(0)
    end

    it "keeps a cell's saved hours when a new value is refused" do
      enter(Date.new(2026, 12, 21), :admin, "1")
      enter(Date.new(2026, 12, 21), :admin, "abc")

      expect(timesheet.reload.hours[:admin]).to eq(1.0)
    end

    it "tells which days can take hours" do
      expect(timesheet.enterable_day?(Date.new(2026, 12, 23))).to be(true)
      expect(timesheet.enterable_day?(Date.new(2026, 12, 24))).to be(false)
      expect(timesheet.enterable_day?(Date.new(2026, 12, 19))).to be(false)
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

  # « Feuilles de temps » (ENG-82).
  describe ".staff_in" do
    let(:next_period) { PayPeriod.new(Date.new(2027, 1, 3)) }

    it "lists active staff, and those deactivated during the period" do
      active = create(:user, :manager)
      left_during = create(:user)
      travel_to(Time.zone.local(2026, 12, 22, 10, 0)) { left_during.update!(active: false) }

      expect(described_class.staff_in(period)).to include(active, left_during)
      expect(described_class.staff_in(next_period)).to include(active)
      expect(described_class.staff_in(next_period)).not_to include(left_during)
    end

    it "leaves out staff deactivated before the period, and accounts made after it" do
      before_period = create(:user)
      travel_to(Time.zone.local(2026, 12, 19, 23, 0)) { before_period.update!(active: false) }
      newcomer = travel_to(Time.zone.local(2027, 1, 5, 9, 0)) { create(:user) }

      expect(described_class.staff_in(period)).not_to include(before_period, newcomer)
    end

    it "keeps listing an account deactivated with no date (before User#deactivated_at existed)" do
      undated = create(:user, :inactive).tap { |u| u.update_column(:deactivated_at, nil) }

      expect(described_class.staff_in(period)).to include(undated)
      expect(described_class.staff_in(PayPeriod.new(Date.new(2027, 1, 3)))).to include(undated)
    end
  end

  describe ".for_staff_in" do
    it "gives the period's timesheets by last then first name, creating the missing ones" do
      zoe = create(:user, first_name: "Zoé", last_name: "Bégin")
      anne = create(:user, first_name: "Anne", last_name: "Bégin")
      aaron = create(:user, first_name: "Aaron", last_name: "Zed")
      described_class.for(aaron, period)

      expect(described_class.for_staff_in(period).map(&:user)).to eq([ anne, zoe, aaron ])
      expect(described_class.for_staff_in(period).count).to eq(3)
      expect(described_class.where(starts_on: period.starts_on).count).to eq(3)
    end

    it "lists anyone with séances or consultations in the period, even if deactivated before it" do
      trainer.update_columns(active: false, deactivated_at: Time.zone.local(2026, 12, 1))
      consulting = create(:user, :inactive).tap { |u| u.update_column(:deactivated_at, nil) }
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      create(:consultation, user: consulting, occurred_at: Time.zone.local(2026, 12, 22, 9, 0))

      expect(described_class.staff_in(period)).to include(trainer, consulting)
    end
  end

  describe "the log of entered hours" do
    let(:manager) { create(:user, :manager) }

    it "logs a change someone else makes, with the hours before and after" do
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 21), column: :admin, hours: "1", by: trainer)
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 21), column: :admin, hours: "1,5", by: manager)
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 21), column: :admin, hours: "", by: manager)

      expect(timesheet.log_entries.order(:id).map { |e| [ e.kind, e.author, e.day, e.column, e.before, e.after ] }).to eq([
        [ "hours", manager, Date.new(2026, 12, 21), "admin", "1.0", "1.5" ],
        [ "hours", manager, Date.new(2026, 12, 21), "admin", "1.5", "0.0" ]
      ])
    end

    it "logs nothing for the owner's own changes, a refused value or an unchanged one" do
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 21), column: :ceg, hours: "2", by: trainer)
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 21), column: :ceg, hours: "2,0", by: manager)
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 21), column: :ceg, hours: "-1", by: manager)
      timesheet.enter_hours(worked_on: Date.new(2026, 12, 24), column: :ceg, hours: "1", by: manager)

      expect(timesheet.log_entries).to be_empty
    end
  end

  # ADR 0004's one exception: a super admin changes a Transmise timesheet.
  describe "#change_transmitted" do
    let(:admin) { create(:user, :admin) }
    let(:super_admin) { create(:user, :super_admin) }
    let(:monday) { Date.new(2026, 12, 21) }

    def transmitted
      seance(prive, Time.zone.local(2026, 12, 21, 9, 0))
      timesheet.enter_hours(worked_on: monday, column: :admin, hours: "2")
      travel_to Time.zone.local(2027, 1, 4, 9, 0)
      timesheet.close!
      timesheet.transmit!(by: admin)
      timesheet
    end

    def change(column, hours, reason: "Faute de frappe à la transmission", on: monday)
      transmitted.change_transmitted(worked_on: on, column: column, hours: hours, reason: reason, by: super_admin)
    end

    it "changes entered hours, logged with who, why, before and after, and leaves it Transmise" do
      result = change(:admin, "1,5")

      fresh = described_class.find(timesheet.id)
      expect(result).to be_persisted
      expect(fresh.days.find { |d| d.date == monday }.hours[:admin]).to eq(1.5)
      expect(fresh).to be_transmise
      expect(fresh.transmitted_changes.map { |c| [ c.author, c.column, c.before, c.after, c.reason ] })
        .to eq([ [ super_admin, "admin", "2.0", "1.5", "Faute de frappe à la transmission" ] ])
    end

    it "changes a saved computed figure, not the séances, and creates no other record" do
      change(:prive_present, "0,75")

      fresh = described_class.find(timesheet.id)
      expect(fresh.days.find { |d| d.date == monday }.hours[:prive_present]).to eq(0.75)
      expect(fresh.hours.total).to eq(2.75)
      expect(Session.where(user: trainer).sum(:duration)).to eq(1.0)
      expect(described_class.where(user: trainer).count).to eq(1)
    end

    it "fills an empty cell and empties one with 0" do
      transmitted
      timesheet.change_transmitted(worked_on: monday + 1, column: :semi_absent, hours: "1", reason: "Oubli", by: super_admin)
      timesheet.change_transmitted(worked_on: monday, column: :admin, hours: "0", reason: "Pas travaillé", by: super_admin)

      fresh = described_class.find(timesheet.id)
      expect(fresh.days.find { |d| d.date == monday + 1 }.hours[:semi_absent]).to eq(1.0)
      expect(fresh.hours[:admin]).to eq(0.0)
      expect(fresh.entries).to be_empty
      expect(fresh.transmitted_changes.map(&:after)).to eq(%w[0.0 1.0])
    end

    it "keeps each change as its own message, newest first" do
      change(:admin, "3")
      timesheet.change_transmitted(worked_on: monday, column: :admin, hours: "4", reason: "Encore", by: super_admin)

      expect(timesheet.transmitted_changes.map { |c| [ c.before, c.after ] }).to eq([ %w[3.0 4.0], %w[2.0 3.0] ])
    end

    it "refuses a change without a reason, and changes nothing" do
      result = change(:admin, "5", reason: "  ")

      expect(result).not_to be_persisted
      expect(result.errors[:reason]).to be_present
      expect(described_class.find(timesheet.id).hours[:admin]).to eq(2.0)
      expect(timesheet.transmitted_changes).to be_empty
    end

    it "refuses bad hours, a day outside the period, an unknown column and the value it already has" do
      transmitted
      attempt = ->(**args) { timesheet.change_transmitted(reason: "x", by: super_admin, **{ worked_on: monday, column: :admin, hours: "1" }.merge(args)) }

      expect(attempt.call(hours: "-1").errors[:after]).to be_present
      expect(attempt.call(hours: "1,333").errors[:after]).to be_present
      expect(attempt.call(hours: "25").errors[:after]).to be_present
      expect(attempt.call(worked_on: Date.new(2027, 1, 3)).errors[:day]).to be_present
      expect(attempt.call(column: :total).errors[:column]).to be_present
      expect(attempt.call(hours: "2").errors[:after]).to eq([ "est déjà la valeur enregistrée" ])
      expect(timesheet.transmitted_changes).to be_empty
    end

    it "refuses a timesheet that isn't Transmise" do
      timesheet.enter_hours(worked_on: monday, column: :admin, hours: "2")

      result = timesheet.change_transmitted(worked_on: monday, column: :admin, hours: "1", reason: "x", by: super_admin)

      expect(result.errors[:base]).to be_present
      expect(described_class.find(timesheet.id).hours[:admin]).to eq(2.0)
    end
  end

  describe "automatic corrections" do
    let(:admin) { create(:user, :admin) }
    let(:monday) { Date.new(2026, 12, 21) }
    let(:nine) { Time.zone.local(2026, 12, 21, 9, 0) }
    # The current timesheet once the first period is Transmise.
    let(:current) { described_class.for(trainer, PayPeriod.new(Date.new(2027, 1, 3))) }

    before { FeatureSwitch.turn_on!(:timesheet_corrections) }

    # Tuesday 5 January, after the first period's transmission.
    def transmit(*sheets)
      travel_to Time.zone.local(2027, 1, 5, 17, 0)
      sheets.each { |sheet| sheet.close! && sheet.transmit!(by: admin) }
    end

    # The after-commit trigger, called directly as the issue asks (Rails runs
    # after_commit in specs too; the calculation is idempotent either way).
    def late(record)
      record.send(:correct_transmitted_hours)
    end

    def corrections_on(sheet = current)
      described_class.find(sheet.id).corrections_list.map { |c| [ c.worked_on, c.column, c.hours.to_f ] }
    end

    # What the day's hours now are, less what was paid and corrected: always
    # 0 after a run.
    def uncorrected(sheet, date)
      sheet.send(:late_differences, date)
    end

    it "puts a séance logged after transmission on the current timesheet, linked, dated and noted" do
      transmit(timesheet)
      session = seance(prive, nine)
      late(session)

      correction = described_class.find(current.id).corrections_list.sole
      expect([ correction.worked_on, correction.column, correction.hours.to_f ]).to eq([ monday, "prive_present", 1.0 ])
      expect(correction.source).to eq(session)
      expect(correction.transmitted_timesheet).to eq(timesheet)
      expect(correction.author).to be_nil
      expect(correction).to be_automatic
      expect(correction.note).to eq("Séance du 21 déc. enregistrée après transmission")
      expect(described_class.find(current.id).hours[:prive_present]).to eq(1.0)
      expect(described_class.find(timesheet.id).hours[:prive_present]).to eq(0.0)
      expect(current.log_entries.sole).to have_attributes(kind: "automatic_correction_changed", author: nil, day: monday,
                                                          column: "prive_present", before: "0.0", after: "1.0",
                                                          reason: "Séance du 21 déc. enregistrée après transmission")
    end

    it "doesn't count the same change twice" do
      transmit(timesheet)
      session = seance(prive, nine)
      2.times { late(session) }

      expect(corrections_on).to eq([ [ monday, "prive_present", 1.0 ] ])
    end

    it "makes the unpaid correction follow the séance: 1 h → 30 min → 1 h leaves nothing" do
      session = seance(prive, nine)
      transmit(timesheet)

      session.update!(duration: 0.5)
      late(session)
      expect(corrections_on).to eq([ [ monday, "prive_present", -0.5 ] ])

      session.update!(duration: 1.0)
      late(session)

      expect(corrections_on).to be_empty
      expect(uncorrected(timesheet, monday)).to be_empty
      expect(current.log_entries.order(:id).map { |e| [ e.kind, e.author, e.before, e.after ] }).to eq([
        [ "automatic_correction_changed", nil, "0.0", "-0.5" ], [ "automatic_correction_changed", nil, "-0.5", "0.0" ]
      ])
    end

    it "rewrites an unpaid correction's note for the change that adjusted it" do
      transmit(timesheet)
      session = seance(prive, nine)
      late(session)

      session.update!(duration: 0.5)
      late(session)

      correction = described_class.find(current.id).corrections_list.sole
      expect([ correction.hours.to_f, correction.note ]).to eq([ 0.5, "Séance du 21 déc. modifiée après transmission" ])
      expect(current.log_entries.order(:id).last).to have_attributes(before: "1.0", after: "0.5",
                                                                     reason: "Séance du 21 déc. modifiée après transmission")
    end

    it "notes « supprimée » when deleting a séance adjusts its unpaid correction" do
      session = seance(prive, nine)
      transmit(timesheet)
      session.update!(duration: 0.5)
      late(session)

      session.destroy!
      late(session)

      correction = described_class.find(current.id).corrections_list.sole
      expect([ correction.hours.to_f, correction.note ]).to eq([ -1.0, "Séance du 21 déc. supprimée après transmission" ])
    end

    it "corrects a paid correction with a new one" do
      session = seance(prive, nine)
      transmit(timesheet)
      session.update!(duration: 0.5)
      late(session)

      travel_to Time.zone.local(2027, 1, 19, 17, 0)
      current.close!
      current.transmit!(by: admin)
      session.update!(duration: 1.0)
      late(session)

      expect(corrections_on).to eq([ [ monday, "prive_present", -0.5 ] ])
      expect(corrections_on(described_class.for(trainer, current.period.next))).to eq([ [ monday, "prive_present", 0.5 ] ])
    end

    it "adjusts the unpaid correction across repeated edits, column by column" do
      session = seance(prive, nine)
      transmit(timesheet)

      session.update!(present: false)
      late(session)
      session.update!(duration: 0.5)
      late(session)

      expect(corrections_on).to eq([ [ monday, "prive_present", -1.0 ], [ monday, "prive_absent", 0.5 ] ])
      expect(uncorrected(timesheet, monday)).to be_empty
    end

    it "moves the hours when the time moves to another day, and back" do
      session = seance(prive, nine)
      transmit(timesheet)

      session.update!(occurred_at: nine + 1.day)
      late(session)

      expect(corrections_on).to eq([ [ monday, "prive_present", -1.0 ], [ monday + 1, "prive_present", 1.0 ] ])
      expect(described_class.find(current.id).corrections_list.map(&:note).uniq)
        .to eq([ "Séance du 21 déc. modifiée après transmission", "Séance du 22 déc. modifiée après transmission" ])

      session.update!(occurred_at: nine)
      late(session)

      expect(corrections_on).to be_empty
    end

    it "corrects both trainers when a séance moves to another trainer" do
      other = create(:user)
      others = described_class.for(other, period)
      session = seance(prive, nine)
      transmit(timesheet, others)

      session.update!(user: other)
      late(session)

      expect(corrections_on).to eq([ [ monday, "prive_present", -1.0 ] ])
      expect(corrections_on(described_class.for(other, current.period))).to eq([ [ monday, "prive_present", 1.0 ] ])
    end

    it "moves an unpaid correction's hours with the séance to the other trainer" do
      other = create(:user)
      others = described_class.for(other, period)
      transmit(timesheet, others)
      session = seance(prive, nine)
      late(session)

      session.update!(user: other)
      late(session)

      expect(corrections_on).to be_empty
      expect(corrections_on(described_class.for(other, current.period))).to eq([ [ monday, "prive_present", 1.0 ] ])
    end

    it "takes the hours off when a paid séance is deleted" do
      session = seance(prive, nine)
      transmit(timesheet)

      session.destroy!
      late(session)

      correction = described_class.find(current.id).corrections_list.sole
      expect([ correction.column, correction.hours.to_f ]).to eq([ "prive_present", -1.0 ])
      expect(correction.note).to eq("Séance du 21 déc. supprimée après transmission")
      expect(correction.source).to be_nil
      expect(correction.source_type).to eq("Session")
    end

    it "drops the unpaid correction of a séance logged late, then deleted" do
      transmit(timesheet)
      session = seance(prive, nine)
      late(session)

      session.destroy!
      late(session)

      expect(corrections_on).to be_empty
      expect(current.log_entries.order(:id).last).to have_attributes(kind: "automatic_correction_changed", before: "1.0", after: "0.0",
                                                                     reason: "Séance du 21 déc. supprimée après transmission")
    end

    it "leaves another source's unpaid correction alone on the same day" do
      paid = seance(prive, nine)
      transmit(timesheet)
      logged_late = seance(prive, nine + 2.hours)
      late(logged_late)

      paid.destroy!
      late(paid)

      expect(described_class.find(current.id).corrections_list.map { |c| [ c.source_id, c.hours.to_f ] })
        .to contain_exactly([ logged_late.id, 1.0 ], [ paid.id, -1.0 ])
      expect(uncorrected(timesheet, monday)).to be_empty
    end

    it "makes one correction for a semi-privé group's edit, linked to the group, and drops it when put back" do
      group = create(:semi_prive_group, size: 3, trainer: trainer, occurred_at: nine)
      transmit(timesheet)

      first = group.sessions.first
      first.present = false
      expect(first.save_with_group).to be(true)
      group.sessions.reload.each { |session| late(session) }

      expect(corrections_on).to eq([ [ monday, "semi_present", -1.0 ], [ monday, "semi_absent", 1.0 ] ])
      expect(described_class.find(current.id).corrections_list.map(&:source).uniq).to eq([ group ])
      expect(described_class.find(current.id).corrections_list.map(&:note).uniq).to eq([ "Semi-privé du 21 déc. modifié après transmission" ])

      last = group.sessions.reload.last
      last.present = true
      expect(last.save_with_group).to be(true)
      group.sessions.reload.each { |session| late(session) }

      expect(corrections_on).to be_empty
    end

    it "corrects a consultation logged after transmission at 1 h" do
      transmit(timesheet)
      late(consultation(nine, present: false))

      correction = described_class.find(current.id).corrections_list.sole
      expect([ correction.column, correction.hours.to_f ]).to eq([ "prive_absent", 1.0 ])
      expect(correction.note).to eq("Consultation du 21 déc. enregistrée après transmission")
    end

    it "takes 0.5 h off when a paid consultation is changed to 30 min" do
      paid = consultation(nine)
      transmit(timesheet)

      paid.update!(duration: 0.5)
      late(paid)

      expect(corrections_on).to eq([ [ monday, "prive_present", -0.5 ] ])
    end

    it "creates nothing for a period not yet Transmise" do
      travel_to Time.zone.local(2027, 1, 4, 9, 0)
      timesheet.close!
      late(seance(prive, nine))

      expect(TimesheetCorrection.count).to eq(0)
      expect(described_class.find(timesheet.id).hours[:prive_present]).to eq(1.0)
    end

    it "creates nothing for a séance before 20 December 2026" do
      earlier = described_class.new(user: trainer, starts_on: Date.new(2026, 12, 6), status: :transmise)
      earlier.save!(validate: false)
      transmit(timesheet)

      late(seance(prive, Time.zone.local(2026, 12, 7, 9, 0)))

      expect(TimesheetCorrection.count).to eq(0)
    end

    it "creates nothing while the timesheet_corrections switch is off" do
      FeatureSwitch.turn_off!(:timesheet_corrections)
      transmit(timesheet)
      late(seance(prive, nine))

      expect(TimesheetCorrection.count).to eq(0)
    end

    it "does nothing when the edit doesn't move hours" do
      session = seance(prive, nine)
      transmit(timesheet)

      session.update!(note: "Client en retard")
      late(session)

      expect(TimesheetCorrection.count).to eq(0)
    end

    it "pays on the next timesheet when the current one was transmitted early" do
      transmit(timesheet)
      current.close!(now: Time.zone.local(2027, 1, 18, 0, 0))
      current.transmit!(by: admin)

      late(create(:session, fliip_service: prive, user: trainer, occurred_at: nine))

      expect(corrections_on).to be_empty
      expect(corrections_on(described_class.for(trainer, current.period.next))).to eq([ [ monday, "prive_present", 1.0 ] ])
    end
  end
end
