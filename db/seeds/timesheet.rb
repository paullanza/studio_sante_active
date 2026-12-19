# Development only (db/seeds.rb loads it in development, never on Render):
# turns every feature switch on, and gives c@c.c (employee) and a@a.a (admin)
# séances in each pay category and consultations in every kept period, from
# PayPeriod::FIRST_KEPT (27 Sep 2026 in development, ENG-242) up to the one
# « Feuille de temps » opens on, with half-hour séances, absences, -24h and
# some confirmed. Past periods leave a few séances out, so they don't all
# look alike, and are confirmed. Idempotent: switches already on stay as they
# are, and each period's séances are written once, so a later run fills the
# periods that have started since. Everything it writes carries SEED_NOTE,
# so it can be removed:
#   Session.where(note: "[seed timesheet]").delete_all
#   Consultation.where(note: "[seed timesheet]").delete_all
module TimesheetSeed
  SEED_NOTE = "[seed timesheet]".freeze
  TRAINERS = %w[c@c.c a@a.a].freeze
  # How many services per pay category the past periods' séances take turns
  # on, so no one client's service takes them all.
  POOL_SIZE = 8

  # [day of the period (0–13), hour, pay category, duration, outcome, confirmed]
  SEANCES = [
    [ 0, 9, :entrainement_prive, 1.0, :present, true ],
    [ 1, 8, :entrainement_prive, 1.0, :present, true ],
    [ 1, 9, :entrainement_prive, 0.5, :present, false ],
    [ 1, 17, :semi_prive, 1.0, :present, false ],
    [ 2, 10, :services_speciaux, 1.0, :present, false ],
    [ 2, 11, :entrainement_prive, 1.0, :absence, false ],
    [ 4, 18, :semi_prive, 1.0, :moins24, false ],
    [ 7, 9, :entrainement_prive, 1.0, :present, false ],
    [ 8, 12, :services_speciaux, 0.5, :present, false ],
    [ 8, 13, :semi_prive, 0.5, :present, false ],
    [ 9, 7, :entrainement_prive, 1.0, :moins24, false ],
    [ 11, 16, :semi_prive, 1.0, :absence, false ],
    [ 12, 10, :services_speciaux, 1.0, :present, false ]
  ].freeze

  # [day of the period, hour, present, confirmed]
  CONSULTATIONS = [
    [ 1, 12, true, true ],
    [ 3, 15, false, false ],
    [ 9, 11, true, false ]
  ].freeze

  PROSPECTS = [ %w[Camille Gagnon], %w[Maxime Côté], %w[Élodie Fortin] ].freeze

  module_function

  def run
    FeatureSwitch::NAMES.each { |name| FeatureSwitch.turn_on!(name) }
    puts "Feature switches on: #{FeatureSwitch::NAMES.join(', ')}"

    trainers = User.where(email: TRAINERS).to_a
    missing = Timesheet::CATEGORY_PREFIXES.keys - service_pool.keys.map(&:to_s)
    return puts("Timesheet seed: no live service for #{missing.join(', ')}") if missing.any? || trainers.empty?

    Timesheet.periods.each_with_index { |period, age| seed_period(period, age, trainers) }
  end

  # `age`: 0 for the period the timesheet opens on, 1 for the one before...
  def seed_period(period, age, trainers)
    return puts("Timesheet seed: already there for #{period.label}") if Session.in_period(period).exists?(note: SEED_NOTE)

    admin = User.find_by(email: "a@a.a")
    now = Time.current
    sessions = []
    consultations = []

    trainers.each do |user|
      SEANCES.each_with_index do |(offset, hour, category, duration, outcome, confirmed), i|
        next unless keep?(i, age)

        confirmed ||= age.positive?
        service = service(category, i + age)
        sessions << { user_id: user.id, created_by_id: user.id, fliip_service_id: service.id, fliip_user_id: service.fliip_user_id,
                      session_type: (outcome == :absence ? 1 : 0), present: (outcome == :present), duration: duration,
                      occurred_at: at(period, offset, hour), confirmed: confirmed, confirmed_at: (now if confirmed),
                      confirmed_by_id: (admin&.id if confirmed), note: SEED_NOTE, created_at: now, updated_at: now }
      end

      CONSULTATIONS.each_with_index do |(offset, hour, present, confirmed), i|
        first_name, last_name = PROSPECTS[(i + age) % PROSPECTS.size]
        confirmed ||= age.positive?
        consultations << { user_id: user.id, created_by_id: user.id, first_name: first_name, last_name: last_name,
                           phone_number: "51455501#{i}#{user.id % 10}", present: present,
                           occurred_at: at(period, offset, hour), confirmed: confirmed, confirmed_at: (now if confirmed),
                           confirmed_by_id: (admin&.id if confirmed), note: SEED_NOTE, created_at: now, updated_at: now }
      end
    end

    Session.insert_all!(sessions)
    Consultation.insert_all!(consultations)
    puts "Timesheet seed: #{sessions.size} séances, #{consultations.size} consultations " \
         "for #{trainers.map(&:email).join(', ')} in #{period.label}"
  end

  # The period the timesheet opens on keeps every row; each past period
  # leaves out a different quarter of them.
  def keep?(index, age)
    age.zero? || (index + age) % 4 != 0
  end

  def at(period, offset, hour)
    day = period.starts_on + offset
    Time.zone.local(day.year, day.month, day.day, hour, 0)
  end

  # One live service per pay category, the same ones every run.
  def pick_services
    service_pool.transform_values(&:first)
  end

  # The `index`-th service of the category's pool, wrapping round.
  def service(category, index)
    pool = service_pool.fetch(category)
    pool[index % pool.size]
  end

  # Up to POOL_SIZE live services per pay category, the same ones every run.
  # Services whose dates cover every kept period (within the séance's
  # 30 days either side) come first, so a past séance would also pass the
  # booking checks; a category with none falls back to any live service.
  def service_pool
    @service_pool ||= begin
      live = FliipService.where(missing_from_fliip_at: nil).where.not(purchase_status: "C")
                         .where.not(fliip_user_id: FliipUser.where.not(missing_from_fliip_at: nil).select(:id))
                         .joins(:service_definition).where.not(service_definitions: { pay_category: nil })
                         .order(:id).includes(:service_definition)
      covering = live.where(start_date: ..(Timesheet.first_period.starts_on + 30), expire_date: (Timesheet.default_period.ends_on - 30)..)
      by_category = ->(relation) { relation.to_a.group_by { |service| service.service_definition.pay_category.to_sym } }
      by_category.call(live).merge(by_category.call(covering)).transform_values { |list| list.first(POOL_SIZE) }
    end
  end
end

# One long day on c@c.c's timesheet, 10 séances across the pay categories
# and 2 consultations, so a busy day's expanded row can be reviewed.
# Idempotent. Remove with:
#   Session.where(note: "[seed timesheet long day]").delete_all
#   Consultation.where(note: "[seed timesheet long day]").delete_all
module TimesheetLongDaySeed
  SEED_NOTE = "[seed timesheet long day]".freeze
  OFFSET = 3 # Wednesday of week 1

  # [hour, minute, pay category, duration, outcome]
  SEANCES = [
    [ 6, 0, :entrainement_prive, 1.0, :present ],
    [ 7, 0, :entrainement_prive, 1.0, :present ],
    [ 8, 0, :semi_prive, 1.0, :present ],
    [ 9, 0, :entrainement_prive, 0.5, :absence ],
    [ 9, 30, :services_speciaux, 0.5, :present ],
    [ 10, 0, :services_speciaux, 1.0, :present ],
    [ 12, 0, :entrainement_prive, 1.0, :moins24 ],
    [ 16, 0, :semi_prive, 1.0, :present ],
    [ 17, 0, :entrainement_prive, 1.0, :present ],
    [ 18, 0, :semi_prive, 0.5, :moins24 ]
  ].freeze

  module_function

  def run
    return puts("Timesheet long day seed: already there") if Session.exists?(note: SEED_NOTE)

    user = User.find_by(email: "c@c.c")
    services = TimesheetSeed.pick_services
    return puts("Timesheet long day seed: no c@c.c or services") unless user && services.size == 3

    day = Timesheet.default_period.starts_on + OFFSET
    now = Time.current
    at = ->(hour, minute) { Time.zone.local(day.year, day.month, day.day, hour, minute) }
    rows = SEANCES.map do |hour, minute, category, duration, outcome|
      service = services.fetch(category)
      { user_id: user.id, created_by_id: user.id, fliip_service_id: service.id, fliip_user_id: service.fliip_user_id,
        session_type: (outcome == :absence ? 1 : 0), present: (outcome == :present), duration: duration,
        occurred_at: at.call(hour, minute), confirmed: false, note: SEED_NOTE, created_at: now, updated_at: now }
    end
    Session.insert_all!(rows)
    Consultation.insert_all!([ [ 11, true, %w[Julien Lavoie] ], [ 14, false, %w[Marie Bouchard] ] ].each_with_index.map do |(hour, present, (first, last)), i|
      { user_id: user.id, created_by_id: user.id, first_name: first, last_name: last, phone_number: "514555090#{i}",
        present: present, occurred_at: at.call(hour, 0), confirmed: false, note: SEED_NOTE, created_at: now, updated_at: now }
    end)
    puts "Timesheet long day seed: #{rows.size} séances and 2 consultations for c@c.c on #{day}"
  end
end

# Semi-privé groups (ENG-234): on c@c.c's and a@a.a's timesheets in the
# period the timesheet opens on, one of 3 clients present and one of 2
# absent, each counted once; one a period on c@c.c's past timesheets. Uses
# the clients of db/seeds/semi_prive.rb, each on their own semi-privé
# service, whose dates it stretches back to the first kept period. Idempotent:
# written once per period. Remove with:
#   SemiPriveGroup.where(id: Session.where(note: "[seed timesheet group]").select(:semi_prive_group_id)).destroy_all
module TimesheetGroupSeed
  SEED_NOTE = "[seed timesheet group]".freeze

  # [day of the period, hour, clients, present, duration]
  GROUPS = [
    [ 2, 17, 3, true, 1.0 ],
    [ 10, 18, 2, false, 1.0 ]
  ].freeze

  module_function

  def run
    services = FliipService.where(remote_purchase_id: SEMI_PRIVE_SEED_PURCHASES).order(:remote_purchase_id)
    return puts("Timesheet group seed: skipped, no semi-privé seed clients") if services.size < 3

    first_day = Timesheet.first_period.starts_on
    services.where(start_date: first_day..).update_all(start_date: first_day, purchase_date: first_day.in_time_zone)
    Timesheet.periods.each_with_index { |period, age| seed_period(period, age, services.to_a) }
  end

  def seed_period(period, age, services)
    return puts("Timesheet group seed: already there for #{period.label}") if Session.in_period(period).exists?(note: SEED_NOTE)

    emails = age.zero? ? TimesheetSeed::TRAINERS : [ "c@c.c" ]
    groups = age.zero? ? GROUPS : [ GROUPS[age % GROUPS.size] ]
    trainers = User.where(email: emails).to_a
    return puts("Timesheet group seed: skipped, no #{emails.join(', ')}") if trainers.empty?

    now = Time.current
    count = 0
    trainers.product(groups).each do |user, (offset, hour, size, present, duration)|
      # Written row by row like the other timesheet seeds (the period may not
      # have started), so the group skips its own checks; they hold anyway.
      SemiPriveGroup.transaction do
        group_id = SemiPriveGroup.insert!({ created_at: now, updated_at: now }, returning: :id).rows.first.first
        rows = services.first(size).map do |service|
          { semi_prive_group_id: group_id, user_id: user.id, created_by_id: user.id, fliip_service_id: service.id,
            fliip_user_id: service.fliip_user_id, session_type: 0, present: present, duration: duration,
            occurred_at: TimesheetSeed.at(period, offset, hour), confirmed: age.positive?, note: SEED_NOTE,
            created_at: now, updated_at: now }
        end
        Session.insert_all!(rows)
      end
      count += 1
    end
    puts "Timesheet group seed: #{count} semi-privé groups for #{trainers.map(&:email).join(', ')} in #{period.label}"
  end
end

# Day notes on c@c.c's timesheets: in the period the timesheet opens on, two
# on the first Monday and one on the Wednesday, edited; in each past period,
# two of PAST_NOTES. Idempotent: written only while that timesheet has no
# notes. Remove with:
#   TimesheetNote.where(timesheet: Timesheet.where(user: User.find_by(email: "c@c.c"))).delete_all
module TimesheetNotesSeed
  # [day of the period, minutes after its 18:00, body]
  NOTES = [
    [ 1, 0, "Formation CEG de 13 h à 15 h." ],
    [ 1, 20, "Remplacé Marc au comptoir pendant 30 min." ],
    [ 3, 0, "Longue journée : deux clients déplacés à l'après-midi." ]
  ].freeze

  # [day of the period, body], two a period, taking turns.
  PAST_NOTES = [
    [ 2, "Réunion d'équipe de 12 h à 13 h, comptée en Admin." ],
    [ 4, "Client arrivé 20 min en retard, séance écourtée." ],
    [ 8, "Inventaire du comptoir avec Julie." ],
    [ 9, "Mise à jour des dossiers de trois clients." ],
    [ 11, "Formation premiers soins le matin." ],
    [ 12, "Échange de quart avec Marc pour le samedi." ]
  ].freeze

  module_function

  def run
    user = User.find_by(email: "c@c.c")
    return puts("Timesheet notes seed: no c@c.c") unless user

    Timesheet.periods.each_with_index do |period, age|
      timesheet = Timesheet.for(user, period)
      next puts("Timesheet notes seed: already there for #{period.label}") if timesheet.notes.exists?

      age.zero? ? seed_current(timesheet, user) : seed_past(timesheet, user, age)
    end
  end

  def seed_current(timesheet, user)
    NOTES.each do |offset, minutes, body|
      day = timesheet.starts_on + offset
      at = Time.zone.local(day.year, day.month, day.day, 18, 0) + minutes.minutes
      timesheet.notes.create!(author: user, day: day, body: body, created_at: at, updated_at: at)
    end
    # The last one edited the next morning, so « Modifiée par » shows.
    edited = timesheet.notes.chronological.last
    edited.update!(body: "#{edited.body} Rattrapé le lendemain.", editor: user, edited_at: edited.created_at + 15.hours)
    puts "Timesheet notes seed: #{NOTES.size} notes for c@c.c in #{timesheet.period.label}"
  end

  def seed_past(timesheet, user, age)
    notes = [ PAST_NOTES[(2 * age) % PAST_NOTES.size], PAST_NOTES[((2 * age) + 1) % PAST_NOTES.size] ]
    notes.each do |offset, body|
      day = timesheet.starts_on + offset
      at = Time.zone.local(day.year, day.month, day.day, 18, 0)
      timesheet.notes.create!(author: user, day: day, body: body, created_at: at, updated_at: at)
    end
    puts "Timesheet notes seed: #{notes.size} notes for c@c.c in #{timesheet.period.label}"
  end
end

TimesheetSeed.run
TimesheetLongDaySeed.run
TimesheetGroupSeed.run
TimesheetNotesSeed.run
