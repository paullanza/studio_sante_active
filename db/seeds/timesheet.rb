# Development only (db/seeds.rb loads it in development, never on Render):
# turns every feature switch on, and gives c@c.c (employee) and a@a.a (admin)
# séances in each pay category and consultations in the period their
# « Feuille de temps » opens on, with half-hour séances, absences, -24h and
# some confirmed. Idempotent: switches already on stay as they are, and the
# séances are written once. Everything it writes carries SEED_NOTE, so it can
# be removed:
#   Session.where(note: "[seed timesheet]").delete_all
#   Consultation.where(note: "[seed timesheet]").delete_all
module TimesheetSeed
  SEED_NOTE = "[seed timesheet]".freeze
  TRAINERS = %w[c@c.c a@a.a].freeze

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

    return puts("Timesheet seed: already there") if Session.exists?(note: SEED_NOTE)

    trainers = User.where(email: TRAINERS).to_a
    services = pick_services
    missing = Timesheet::CATEGORY_PREFIXES.keys - services.keys.map(&:to_s)
    return puts("Timesheet seed: no live service for #{missing.join(', ')}") if missing.any? || trainers.empty?

    period = Timesheet.default_period
    now = Time.current
    sessions = []
    consultations = []

    trainers.each do |user|
      SEANCES.each do |offset, hour, category, duration, outcome, confirmed|
        service = services.fetch(category)
        at = at(period, offset, hour)
        sessions << { user_id: user.id, created_by_id: user.id, fliip_service_id: service.id, fliip_user_id: service.fliip_user_id,
                      session_type: (outcome == :absence ? 1 : 0), present: (outcome == :present), duration: duration,
                      occurred_at: at, confirmed: confirmed, confirmed_at: (now if confirmed), note: SEED_NOTE,
                      created_at: now, updated_at: now }
      end

      CONSULTATIONS.each_with_index do |(offset, hour, present, confirmed), i|
        first_name, last_name = PROSPECTS[i]
        consultations << { user_id: user.id, created_by_id: user.id, first_name: first_name, last_name: last_name,
                           phone_number: "51455501#{i}#{user.id % 10}", present: present,
                           occurred_at: at(period, offset, hour), confirmed: confirmed, confirmed_at: (now if confirmed),
                           note: SEED_NOTE, created_at: now, updated_at: now }
      end
    end

    Session.insert_all!(sessions)
    Consultation.insert_all!(consultations)
    puts "Timesheet seed: #{sessions.size} séances, #{consultations.size} consultations " \
         "for #{trainers.map(&:email).join(', ')} in #{period.label}"
  end

  def at(period, offset, hour)
    day = period.starts_on + offset
    Time.zone.local(day.year, day.month, day.day, hour, 0)
  end

  # One live service per pay category, the same ones every run.
  def pick_services
    FliipService.where(missing_from_fliip_at: nil).where.not(purchase_status: "C")
                .where.not(fliip_user_id: FliipUser.where.not(missing_from_fliip_at: nil).select(:id))
                .joins(:service_definition).where.not(service_definitions: { pay_category: nil })
                .order(:id).includes(:service_definition).to_a
                .group_by { |service| service.service_definition.pay_category.to_sym }
                .transform_values(&:first)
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

# Semi-privé groups (ENG-234) on c@c.c's and a@a.a's timesheets: one of 3
# clients present and one of 2 absent, each counted once. Uses the clients of
# db/seeds/semi_prive.rb, each on their own semi-privé service. Idempotent.
# Remove with:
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
    return puts("Timesheet group seed: already there") if Session.exists?(note: SEED_NOTE)

    trainers = User.where(email: TimesheetSeed::TRAINERS).to_a
    services = FliipService.where(remote_purchase_id: SEMI_PRIVE_SEED_PURCHASES).order(:remote_purchase_id).to_a
    return puts("Timesheet group seed: skipped, no semi-privé seed clients") if trainers.empty? || services.size < 3

    period = Timesheet.default_period
    now = Time.current
    count = 0
    trainers.product(GROUPS).each do |user, (offset, hour, size, present, duration)|
      # Written row by row like the other timesheet seeds (the period may not
      # have started), so the group skips its own checks; they hold anyway.
      SemiPriveGroup.transaction do
        group_id = SemiPriveGroup.insert!({ created_at: now, updated_at: now }, returning: :id).rows.first.first
        rows = services.first(size).map do |service|
          { semi_prive_group_id: group_id, user_id: user.id, created_by_id: user.id, fliip_service_id: service.id,
            fliip_user_id: service.fliip_user_id, session_type: 0, present: present, duration: duration,
            occurred_at: TimesheetSeed.at(period, offset, hour), confirmed: false, note: SEED_NOTE,
            created_at: now, updated_at: now }
        end
        Session.insert_all!(rows)
      end
      count += 1
    end
    puts "Timesheet group seed: #{count} semi-privé groups for #{trainers.map(&:email).join(', ')} in #{period.label}"
  end
end

# Day notes on c@c.c's timesheet: two on the first Monday, one on the
# Wednesday, edited. Idempotent: written only while that timesheet has no notes.
# Remove with: Timesheet.find_by(user: User.find_by(email: "c@c.c"))&.notes&.delete_all
module TimesheetNotesSeed
  # [day of the period, minutes after its 18:00, body]
  NOTES = [
    [ 1, 0, "Formation CEG de 13 h à 15 h." ],
    [ 1, 20, "Remplacé Marc au comptoir pendant 30 min." ],
    [ 3, 0, "Longue journée : deux clients déplacés à l'après-midi." ]
  ].freeze

  module_function

  def run
    user = User.find_by(email: "c@c.c")
    return puts("Timesheet notes seed: no c@c.c") unless user

    timesheet = Timesheet.for(user, Timesheet.default_period)
    return puts("Timesheet notes seed: already there") if timesheet.notes.exists?

    NOTES.each do |offset, minutes, body|
      day = timesheet.starts_on + offset
      at = Time.zone.local(day.year, day.month, day.day, 18, 0) + minutes.minutes
      timesheet.notes.create!(author: user, day: day, body: body, created_at: at, updated_at: at)
    end
    # The last one edited the next morning, so « Modifiée par » shows.
    edited = timesheet.notes.chronological.last
    edited.update!(body: "#{edited.body} Rattrapé le lendemain.", editor: user, edited_at: edited.created_at + 15.hours)
    puts "Timesheet notes seed: #{NOTES.size} notes for c@c.c"
  end
end

TimesheetSeed.run
TimesheetLongDaySeed.run
TimesheetGroupSeed.run
TimesheetNotesSeed.run
