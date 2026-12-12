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

TimesheetSeed.run
