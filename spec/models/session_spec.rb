require "rails_helper"

RSpec.describe Session, type: :model do
  let(:definition) { create(:service_definition, paid_sessions: 2, free_sessions: 1) }
  let(:service)    { create(:fliip_service, service_definition: definition) }
  let(:staff)      { create(:user) }

  def build_session(**attrs)
    build(:session, fliip_service: service, user: staff, **attrs)
  end

  describe "session type" do
    it "is paid when the client was present" do
      session = create(:session, fliip_service: service, present: true)
      expect(session).to be_paid
    end

    it "is free when the client was absent and free sessions remain" do
      session = create(:session, fliip_service: service, present: false)
      expect(session).to be_free
    end

    it "falls back to paid when the client was absent but no free sessions remain" do
      create(:session, fliip_service: service, present: false, occurred_at: 1.day.ago)
      session = create(:session, fliip_service: service, present: false)

      expect(session).to be_paid
    end


    it "defaults duration to 1 hour" do
      session = create(:session, fliip_service: service, duration: nil)
      expect(session.duration).to eq(1.0)
    end
  end

  describe "quota limits" do
    it "rejects a paid session when no paid sessions remain" do
      create(:session, fliip_service: service, occurred_at: 1.day.ago)
      create(:session, fliip_service: service, occurred_at: 2.days.ago)
      session = build_session(present: true)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include("Aucune séance payante disponible pour ce service.")
    end

    it "rejects a session longer than what remains" do
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 1.5)
      session = build_session(present: true, duration: 1.0)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include("Aucune séance payante disponible pour ce service.")
    end

    it "allows a half-hour session when half an hour remains" do
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 1.5)
      session = build_session(present: true, duration: 0.5)

      expect(session).to be_valid
    end
  end

  describe "service checks" do
    it "rejects a service whose allocation is « à définir »" do
      definition.update_columns(paid_sessions: nil, free_sessions: nil)
      session = build_session(present: false)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to contain_exactly("L'allocation de ce service est à définir.")
    end

    it "rejects a service whose allocation has no pay category" do
      definition.update_columns(pay_category: nil)
      session = build_session(present: false)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to contain_exactly("L'allocation de ce service est à définir.")
    end

    it "rejects a service with no allocation at all" do
      session = build(:session, fliip_service: create(:fliip_service, :without_definition), user: staff)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include("L'allocation de ce service est à définir.")
    end

    it "rejects cancelled services" do
      service.update!(purchase_status: "C")
      session = build_session

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include("Ce service est annulé. Impossible de créer une séance.")
    end

    it "rejects services missing from Fliip" do
      service.update!(missing_from_fliip_at: 1.day.ago)
      session = build_session

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include("Ce service a été retiré de Fliip. Impossible de créer une séance.")
    end

    it "rejects services whose client is missing from Fliip" do
      service.fliip_user.update!(missing_from_fliip_at: 1.day.ago)

      expect(build_session).not_to be_valid
    end

    it "keeps existing sessions valid once their service is flagged" do
      session = build_session
      session.save!
      service.update!(missing_from_fliip_at: 1.day.ago)

      expect(session.reload).to be_valid
    end

    it "rejects a service starting more than 30 days from today" do
      service.update!(start_date: 31.days.from_now.to_date, expire_date: 1.year.from_now.to_date)
      session = build_session(occurred_at: service.start_date)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include(
        "La date de début de ce service est dans plus de 30 jours. Impossible de créer une séance."
      )
    end

    it "rejects a service that ended more than 30 days ago" do
      service.update!(start_date: 1.year.ago.to_date, expire_date: 31.days.ago.to_date)
      session = build_session(occurred_at: service.expire_date)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include(
        "Ce service est terminé depuis plus de 30 jours. Impossible de créer une séance."
      )
    end

    it "accepts a service that ended less than 30 days ago" do
      service.update!(start_date: 1.year.ago.to_date, expire_date: 10.days.ago.to_date)
      expect(build_session).to be_valid
    end

    it "rejects a session dated more than 30 days after the service expired" do
      session = build_session(occurred_at: service.expire_date + 31.days)
      expect(session).not_to be_valid
      expect(session.errors[:base]).to include("Le service est terminé depuis plus de 30 jours.")
    end

    it "rejects a service that belongs to another client" do
      session = build_session(fliip_user: create(:fliip_user))

      expect(session).not_to be_valid
      expect(session.errors[:fliip_service_id]).to include("ne correspond pas au client sélectionné.")
    end

    it "rejects a duplicate booking for the same client, service and time" do
      existing = create(:session, fliip_service: service)
      duplicate = build_session(occurred_at: existing.occurred_at)

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:fliip_user_id]).to include(
        "a déjà une séance prévue à cette heure-là avec ce service."
      )
    end
  end

  describe ".numbers_for" do
    it "numbers séances across services as FliipService#numbered_sessions does" do
      other = create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 10, free_sessions: 0))
      at = ->(svc, time) { create(:session, fliip_service: svc).tap { |s| s.update_columns(occurred_at: time) } }
      first = at.call(service, 3.days.ago)
      second = at.call(service, 2.days.ago)
      elsewhere = at.call(other, 1.day.ago)
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 2).update_columns(created_at: 4.days.ago)

      numbers = described_class.numbers_for([ second, elsewhere, first ])

      expect(numbers).to eq(first.id => 3.0, second.id => 4.0, elsewhere.id => 1.0)
      expect(numbers.values_at(first.id, second.id)).to eq(service.numbered_sessions.reverse.map(&:last))
    end

    it "numbers absences separately from séances, each with its own adjustments" do
      roomy = create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 20, free_sessions: 5))
      seance, absence, second_absence, second_seance = [ true, false, false, true ].each_with_index.map do |present, index|
        create(:session, fliip_service: roomy, present: present, occurred_at: (5 - index).days.ago)
      end
      create(:service_usage_adjustment, fliip_service: roomy, kind: :free_used, amount: 1).update_columns(created_at: 10.days.ago)

      numbers = described_class.numbers_for([ second_seance, second_absence, absence, seance ])

      expect(numbers).to eq(seance.id => 1.0, absence.id => 2.0, second_absence.id => 3.0, second_seance.id => 2.0)
      expect(numbers.to_a).to eq(roomy.numbered_sessions.map { |session, number| [ session.id, number ] })
    end

    it "returns an empty hash for no séances" do
      expect(described_class.numbers_for([])).to eq({})
    end
  end

  describe ".confirm" do
    let(:admin) { create(:user, :admin) }

    it "confirms only unconfirmed sessions, records who did it, and returns the count" do
      first  = create(:session, fliip_service: service, occurred_at: 1.day.ago)
      second = create(:session, fliip_service: service, occurred_at: 2.days.ago)
      second.update_columns(confirmed: true)

      expect(described_class.confirm([first.id, second.id], by: admin)).to eq(1)
      expect(first.reload).to have_attributes(confirmed: true, confirmed_by: admin)
      expect(first.confirmed_at).to be_present
      expect(second.reload.confirmed_by).to be_nil
    end

    it "returns 0 for no ids" do
      expect(described_class.confirm([], by: admin)).to eq(0)
    end
  end

  describe ".in_period" do
    it "keeps the séances from Sunday 00:00 to Saturday 23:59 of the period" do
      period = PayPeriod.containing(Date.new(2026, 11, 8))
      roomy = create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 10, free_sessions: 0))
      at = ->(time) { create(:session, fliip_service: roomy).tap { |s| s.update_columns(occurred_at: time) } }
      inside_first = at.call(Time.zone.local(2026, 11, 8, 0, 0))
      inside_last = at.call(Time.zone.local(2026, 11, 21, 23, 30))
      at.call(Time.zone.local(2026, 11, 7, 23, 30))
      at.call(Time.zone.local(2026, 11, 22, 0, 0))

      expect(described_class.in_period(period)).to contain_exactly(inside_first, inside_last)
    end
  end

  describe "defaults and validations" do
    it "defaults created_by to the responsible user" do
      session = build_session(created_by: nil)
      session.save!

      expect(session.created_by).to eq(staff)
    end

    it "rejects a non-positive duration" do
      session = build_session(duration: -1)

      expect(session).not_to be_valid
      expect(session.errors[:duration]).to be_present
    end

    it "accepts only 1 h or 30 min" do
      expect(build_session(duration: 1.0)).to be_valid
      expect(build_session(duration: 0.5)).to be_valid

      session = build_session(duration: 2.0)
      expect(session).not_to be_valid
      expect(session.errors[:duration]).to include("doit être 1 h ou 30 min")
    end

    it "refuses 1 h 30 on a service that isn't a 90-minute one" do
      session = build_session(duration: 1.5)

      expect(session).not_to be_valid
      expect(session.errors[:duration]).to include("doit être 1 h ou 30 min")
    end
  end

  describe "status and ordering scopes" do
    let(:roomy) { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 20, free_sessions: 5)) }
    let!(:older) { create(:session, fliip_service: roomy, occurred_at: 2.days.ago.change(min: 0)) }
    let!(:newer) { create(:session, fliip_service: roomy, occurred_at: 1.day.ago.change(min: 0)) }

    it "treats nil and false as unconfirmed" do
      older.update_columns(confirmed: nil)
      newer.update_columns(confirmed: true)

      expect(described_class.unconfirmed).to contain_exactly(older)
      expect(described_class.confirmed).to contain_exactly(newer)
    end

    it "orders by occurred_at" do
      expect(described_class.order_by_occurred_at_desc).to eq([newer, older])
      expect(described_class.order_by_occurred_at_asc).to eq([older, newer])
    end
  end

  describe "filters" do
    # Freeze time before the let! records: the service factory dates itself from "now".
    before { travel_to Time.zone.local(2026, 10, 25, 12) }

    let(:roomy)  { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 20, free_sessions: 5)) }
    let(:other)  { create(:user) }
    let!(:present_paid) do
      create(:session, fliip_service: roomy, user: staff, present: true, occurred_at: Time.zone.local(2026, 10, 5, 10))
    end
    let!(:absent_free) do
      create(:session, fliip_service: roomy, user: other, present: false, occurred_at: Time.zone.local(2026, 10, 20, 10))
    end

    it ".by_employee filters by user and ignores a blank id" do
      expect(described_class.by_employee(staff.id)).to contain_exactly(present_paid)
      expect(described_class.by_employee("")).to contain_exactly(present_paid, absent_free)
    end

    it ".date_between filters on the occurred_at date, open on either side" do
      expect(described_class.date_between("2026-10-01", "2026-10-10")).to contain_exactly(present_paid)
      expect(described_class.date_between("2026-10-15", nil)).to contain_exactly(absent_free)
      expect(described_class.date_between(nil, nil)).to contain_exactly(present_paid, absent_free)
    end

    it ".created_between filters on created_at" do
      present_paid.update_columns(created_at: Time.zone.local(2026, 9, 1))

      expect(described_class.created_between("2026-10-01", nil)).to contain_exactly(absent_free)
      expect(described_class.created_between(nil, "2026-09-02")).to contain_exactly(present_paid)
    end

    it ".present_value accepts yes, no, both or nothing" do
      expect(described_class.present_value("yes")).to contain_exactly(present_paid)
      expect(described_class.present_value(["no"])).to contain_exactly(absent_free)
      expect(described_class.present_value(%w[yes no])).to contain_exactly(present_paid, absent_free)
      expect(described_class.present_value(nil)).to contain_exactly(present_paid, absent_free)
    end

    it ".of_type accepts paid, free, both or nothing" do
      expect(described_class.of_type("paid")).to contain_exactly(present_paid)
      expect(described_class.of_type(["free"])).to contain_exactly(absent_free)
      expect(described_class.of_type(%w[paid free])).to contain_exactly(present_paid, absent_free)
      expect(described_class.of_type([])).to contain_exactly(present_paid, absent_free)
    end

    it ".apply_filters chains the filters, including a client name search" do
      roomy.fliip_user.update!(user_firstname: "Gabrielle", user_lastname: "Tremblay")

      result = described_class.apply_filters(q: "Gabri", employee_id: other.id, present: ["no"], session_type: ["free"])
      expect(result).to contain_exactly(absent_free)

      expect(described_class.apply_filters(q: "Personne")).to be_empty
    end

    it ".search_names ignores accents, both ways" do
      roomy.fliip_user.update!(user_firstname: "Hélène", user_lastname: "Bélanger")

      expect(described_class.search_names("helene belanger")).to contain_exactly(*described_class.where(fliip_user: roomy.fliip_user))
      expect(described_class.search_names("Hélène")).to contain_exactly(*described_class.where(fliip_user: roomy.fliip_user))
    end
  end

  describe "display helpers" do
    it "#duration_display names full and half hours" do
      expect(build_session(duration: 1.0).duration_display).to eq("1 heure")
      expect(build_session(duration: 0.5).duration_display).to eq("Demi-heure")
      expect(build_session(duration: 1.5).duration_display).to eq("1 h 30")
    end

    it "#presence_label and #presence_badge_variant reflect presence and type" do
      present = build_session(present: true, session_type: :paid)
      late    = build_session(present: false, session_type: :paid)
      absence = build_session(present: false, session_type: :free)

      expect([present, late, absence].map(&:presence_label)).to eq(["Présent", "Absent (-24h)", "Absent"])
      expect([present, late, absence].map(&:presence_badge_variant)).to eq(%w[bg-success bg-danger bg-warning])
    end

    it "#presence_with_duration_label combines both" do
      expect(build_session(present: true, duration: 0.5).presence_with_duration_label).to eq("Demi-heure Présent")
    end

    it "#date_time_label and #created_at_label format in dd/mm/yyyy" do
      session = build_session(occurred_at: Time.zone.local(2026, 3, 4, 9, 30), created_at: Time.zone.local(2026, 3, 5, 8, 0))

      expect(session.date_time_label).to eq("04/03/2026 09:30")
      expect(session.created_at_label).to eq("créé : 05/03/2026 08:00")
      expect(build_session(occurred_at: nil).date_time_label).to eq("")
    end
  end

  describe "sequence numbers" do
    let(:roomy) { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 20, free_sessions: 5)) }
    let!(:first)  { create(:session, fliip_service: roomy, occurred_at: 3.days.ago.change(min: 0)) }
    let!(:second) { create(:session, fliip_service: roomy, occurred_at: 2.days.ago.change(min: 0)) }

    it "counts paid sessions in occurred_at order" do
      expect(first.sequence_number_in_service).to eq(1.0)
      expect(second.sequence_label).to eq("Séance #2")
    end

    it "adds used adjustments that existed before the session" do
      adjustment = create(:service_usage_adjustment, fliip_service: roomy, kind: :paid_used, amount: 0.5)
      adjustment.update_columns(created_at: 4.days.ago)
      create(:service_usage_adjustment, fliip_service: roomy, kind: :paid_used, amount: 3)

      expect(second.adjustments_used_before_self).to eq(0.5)
      expect(second.sequence_label).to eq("Séance #2.5")
    end

    it "labels absences separately" do
      absence = create(:session, fliip_service: roomy, present: false, occurred_at: 1.day.ago.change(min: 0))

      expect(absence).to be_free
      expect(absence.sequence_label).to eq("Absence #1")
    end

    it "is nil without an occurred_at" do
      expect(build(:session, occurred_at: nil).sequence_label).to be_nil
    end
  end

  describe "#outcome and #outcome_label" do
    it "is Présent·e when present, -24h when charged while absent, Absence when an absence was used" do
      expect(build_session(session_type: :paid, present: true).outcome).to eq(:chargee)
      expect(build_session(session_type: :paid, present: false).outcome).to eq(:moins24)
      expect(build_session(session_type: :free, present: false).outcome).to eq(:absence)

      expect(build_session(session_type: :paid, present: true).outcome_label).to eq("Présent·e")
      expect(build_session(session_type: :paid, present: false).outcome_label).to eq("-24h")
      expect(build_session(session_type: :free, present: false).outcome_label).to eq("Absence")
    end
  end

  describe "editing a séance" do
    # definition: 2 paid séances, 1 absence.
    it "keeps a 1 h absence free when cut to 30 min, though no other absence is left" do
      session = create(:session, fliip_service: service, present: false)
      session.update!(duration: 0.5)

      expect(session).to be_free
    end

    it "turns a present séance into an absence when one is left" do
      session = create(:session, fliip_service: service, present: true)
      session.update!(present: false)

      expect(session).to be_free
    end

    it "turns a present séance into a -24h when no absence is left" do
      create(:session, fliip_service: service, present: false, occurred_at: 2.days.ago.change(min: 0))
      session = create(:session, fliip_service: service, present: true)
      session.update!(present: false)

      expect(session).to be_paid
      expect(session.outcome).to eq(:moins24)
    end

    it "allows 30 min → 1 h when exactly 30 min is left" do
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 1.0)
      session = create(:session, fliip_service: service, duration: 0.5)

      expect(session.update(duration: 1.0)).to be(true)
    end

    it "refuses 30 min → 1 h when nothing is left" do
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 1.5)
      session = create(:session, fliip_service: service, duration: 0.5)

      expect(session.update(duration: 1.0)).to be(false)
      expect(session.errors[:base]).to include("Aucune séance payante disponible pour ce service.")
    end

    it "gives the séance's own usage back in what is left" do
      absence = create(:session, fliip_service: service, present: false)
      paid = create(:session, fliip_service: service, present: true, occurred_at: 2.days.ago.change(min: 0))

      expect(absence.free_left_excluding_self).to eq(1.0)
      expect(absence.paid_left_excluding_self).to eq(1.0)
      expect(paid.paid_left_excluding_self).to eq(2.0)
    end

    it "doesn't recalculate on a note-only change" do
      session = create(:session, fliip_service: service, present: false)
      definition.update!(free_sessions: 0)

      expect(session.update(note: "Nouvelle note")).to be(true)
      expect(session.reload).to be_free
    end
  end

  describe "#duration_short" do
    it "shows hours and minutes" do
      expect(build_session(duration: 1.0).duration_short).to eq("1 h")
      expect(build_session(duration: 0.5).duration_short).to eq("30 min")
      expect(build_session(duration: 1.5).duration_short).to eq("1 h 30")
    end
  end

  describe "semi-privé services" do
    let(:semi_prive) { create(:service_definition, :semi_prive) }
    let(:semi_prive_service) { create(:fliip_service, service_definition: semi_prive) }

    it "refuses a single séance on a semi-privé service, outside a group" do
      session = build(:session, fliip_service: semi_prive_service, user: staff)

      expect(session).not_to be_valid
      expect(session.errors[:base]).to include(Session::SEMI_PRIVE_ALONE_MESSAGE)
    end

    it "books a single séance on a semi-privé service when groups aren't required (timesheet switch off)" do
      session = build(:session, fliip_service: semi_prive_service, user: staff)
      session.semi_prive_group_required = false

      expect(session).to be_valid
    end

    it "keeps semi-privé séances logged before groups editable one at a time" do
      # Logged one client at a time, before the allocation was semi-privé.
      session = create(:session, fliip_service: service, user: staff)
      definition.update!(pay_category: :semi_prive)

      session.note = "Modifiée"
      expect(session.save).to be(true)
      expect(session.semi_prive_group).to be_nil
    end

    it "is bookable in a group" do
      group = create(:semi_prive_group, size: 2)

      expect(group.sessions).to all(be_persisted)
      expect(group.sessions.map(&:semi_prive_group)).to all(eq(group))
    end
  end

  describe "editing a semi-privé" do
    let(:trainer) { create(:user) }
    let(:group)   { create(:semi_prive_group, size: 3, trainer: trainer, occurred_at: 1.day.ago.change(hour: 10, min: 0)) }
    let(:edited)  { group.sessions.first }
    let(:partners) { group.sessions.drop(1) }

    it "applies a new time, duration and presence to every séance of the group" do
      edited.assign_attributes(occurred_at: 1.day.ago.change(hour: 14, min: 0), duration: 0.5, present: false)

      expect(edited.save_with_group).to be(true)
      group.sessions.each(&:reload)
      shared = group.sessions.map { |s| [ s.occurred_at, s.duration, s.present ] }.uniq
      expect(shared).to eq([ [ 1.day.ago.change(hour: 14, min: 0), 0.5, false ] ])
    end

    it "keeps the note to the edited séance" do
      edited.note = "Arrivée en retard"
      edited.save_with_group

      expect(edited.reload.note).to eq("Arrivée en retard")
      expect(partners.map { |s| s.reload.note }).to all(be_nil)
    end

    it "moves every séance to the new trainer" do
      other = create(:user)
      edited.user = other
      edited.save_with_group

      expect(group.sessions.map { |s| s.reload.user_id }).to all(eq(other.id))
    end

    it "chooses each séance's outcome again from its own service" do
      # The second client has no absence left: -24h; the others use an absence.
      create(:service_usage_adjustment, fliip_service: partners.first.fliip_service, kind: :free_used, amount: 2)
      edited.present = false

      expect(edited.save_with_group).to be(true)
      expect(group.sessions.map { |s| s.reload.outcome }).to eq(%i[absence moins24 absence])
    end

    it "saves nothing when one séance can't take the change, and names that client in the reason" do
      service = partners.last.fliip_service
      create(:service_usage_adjustment, fliip_service: service, kind: :paid_used, amount: 9.5)
      edited.assign_attributes(occurred_at: 1.day.ago.change(hour: 14, min: 0), duration: 1.0)
      partners.last.update_columns(duration: 0.5)

      expect(edited.save_with_group).to be(false)
      expect(edited.errors[:base]).to include("#{service.fliip_user.full_name} : Aucune séance payante disponible pour ce service.")
      expect(group.sessions.map { |s| s.reload.occurred_at.hour }).to all(eq(10))
    end

    it "edits a semi-privé séance logged before groups on its own" do
      single = create(:session, fliip_service: service, user: staff)

      single.note = "Seule"
      expect(single.save_with_group).to be(true)
      expect(single.reload.note).to eq("Seule")
    end
  end

  describe "removing a séance from a semi-privé" do
    it "removes one client from a group of 3, down to 2" do
      group = create(:semi_prive_group, size: 3)

      expect(group.sessions.first.destroy).to be_truthy
      expect(group.reload.sessions.size).to eq(2)
    end

    it "refuses to remove one client from a group of 2" do
      group = create(:semi_prive_group, size: 2)
      session = group.sessions.first

      expect(session.destroy).to be(false)
      expect(session.errors[:base]).to include(Session::SEMI_PRIVE_LAST_PAIR_MESSAGE)
      expect(group.reload.sessions.size).to eq(2)
    end

    it "deletes a group of 2 with all its séances" do
      group = create(:semi_prive_group, size: 2)

      expect { group.destroy }.to change(Session, :count).by(-2)
    end

    it "tells a group of 2 from a larger one" do
      expect(create(:semi_prive_group, size: 2).sessions.first).to be_last_semi_prive_pair
      expect(create(:semi_prive_group, size: 3).sessions.first).not_to be_last_semi_prive_pair
      expect(create(:session)).not_to be_last_semi_prive_pair
    end

    it "names the group's other séances" do
      group = create(:semi_prive_group, size: 3)
      first, *others = group.sessions

      expect(first.semi_prive_partners).to eq(others)
      expect(create(:session).semi_prive_partners).to eq([])
    end
  end

  describe "90-minute services" do
    let(:ninety_definition) { create(:service_definition, paid_sessions: 1.5, free_sessions: 0) }
    let(:ninety_service)    { create(:fliip_service, service_definition: ninety_definition) }

    def build_ninety(**attrs)
      build(:session, fliip_service: ninety_service, fliip_user: ninety_service.fliip_user, user: staff, **attrs)
    end

    it "allows only 1 h 30 and defaults to it" do
      session = build_ninety(duration: nil)

      expect(session).to be_ninety_minutes
      expect(session.allowed_durations).to eq([ 1.5 ])
      expect(session.default_duration).to eq(1.5)
      expect(session).to be_valid
      expect(session.duration).to eq(1.5)
    end

    it "refuses 1 h and 30 min" do
      [ 1.0, 0.5 ].each do |duration|
        session = build_ninety(duration: duration)

        expect(session).not_to be_valid
        expect(session.errors[:duration]).to include("doit être 1 h 30 pour ce service")
      end
    end

    it "uses 1.5 of the allocation" do
      create(:session, fliip_service: ninety_service, fliip_user: ninety_service.fliip_user, duration: 1.5, present: true)

      expect(ninety_service.reload.paid_used_total).to eq(1.5)
      expect(ninety_service.remaining_paid_sessions).to eq(0)
    end

    it "checks the duration again when it changes on edit" do
      session = create(:session, fliip_service: ninety_service, fliip_user: ninety_service.fliip_user, duration: 1.5)

      session.duration = 1.0
      expect(session).not_to be_valid
      expect(session.errors[:duration]).to include("doit être 1 h 30 pour ce service")
    end

    it "lets an older séance save other edits after its allocation changed" do
      session = create(:session, fliip_service: service, duration: 1.0)
      definition.update!(paid_sessions: 2.5)

      session.reload.note = "Note"
      expect(session).to be_valid
    end
  end

  describe "sorting the service's absences in the save" do
    let(:tight) { create(:fliip_service, service_definition: create(:service_definition, paid_sessions: 12, free_sessions: 2)) }

    def missed(days_ago)
      create(:session, fliip_service: tight, present: false, occurred_at: days_ago.days.ago.change(min: 0))
    end

    it "makes an older missed séance logged late the Absence, and the newest one the -24h" do
      second, third = missed(5), missed(3)
      first = missed(8)

      expect(first).to have_attributes(outcome: :absence, changed?: false)
      expect([ first, second, third ].map { |session| session.reload.outcome }).to eq(%i[absence absence moins24])
      expect(tight.paid_used_total).to eq(1)
    end

    it "gives a freed absence to the next missed séance when one is deleted or becomes present" do
      first, second, third, fourth = [ 9, 8, 7, 6 ].map { |days| missed(days) }

      first.destroy!
      expect([ third, fourth ].map { |session| session.reload.outcome }).to eq(%i[absence moins24])

      second.update!(present: true)
      expect(fourth.reload.outcome).to eq(:absence)
    end

    it "sorts nothing for a present séance or a new note" do
      session = missed(5)
      expect_any_instance_of(FliipService).not_to receive(:sort_absences!)

      create(:session, fliip_service: tight, occurred_at: 4.days.ago.change(min: 0)).destroy!
      session.update!(note: "Malade")
    end
  end
end
