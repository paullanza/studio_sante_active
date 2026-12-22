# Development only (db/seeds.rb loads it in development, never on Render):
# séances and consultations for the dev accounts, so « Personnel » has
# something in every column: services suspended and behind pace today, this
# month's séances with absences and -24h, services ending this month and
# next, some renewed and some not, and consultations, some sold.
#
# It only uses services with no séance yet, so their pace is what it writes.
# Idempotent: it does nothing once its séances exist. Everything it writes
# carries SEED_NOTE, so it can be removed:
#   Session.where(note: "[seed personnel]").delete_all
#   Consultation.where(note: "[seed personnel]").delete_all
module PersonnelSeed
  SEED_NOTE = "[seed personnel]".freeze
  TRAINERS = %w[b@b.b c@c.c d@d.d e@e.e].freeze

  module_function

  def run
    return SeedSupport.note("Already there") if Session.exists?(note: SEED_NOTE)

    @rng = Random.new(223)
    @today = Date.current
    @sessions = []
    @consultations = []
    trainers = User.where(email: TRAINERS).order(:email).to_a
    return SeedSupport.note("No dev accounts") if trainers.empty?

    picks = pick_services
    trainers.each_with_index { |user, i| seed_trainer(user, i, picks) }

    Session.transaction do
      SeedSupport.insert_rows(Session, @sessions)
      SeedSupport.insert_rows(Consultation, @consultations)
    end
    SeedSupport.note "#{@sessions.size} séances, #{@consultations.size} consultations for #{trainers.size} dev accounts"
  end

  def live
    FliipService.where(missing_from_fliip_at: nil).where.not(purchase_status: "C")
                .where.not(fliip_user_id: FliipUser.where.not(missing_from_fliip_at: nil).select(:id))
                .where.not(id: Session.select(:fliip_service_id))
                .where.not(start_date: nil).where.not(expire_date: nil)
  end

  def renewed?(service)
    live.unscope(where: :id).where(fliip_user_id: service.fliip_user_id).where("fliip_services.start_date > ?", service.start_date)
        .where(start_date: (service.expire_date - 30)..(service.expire_date + 60)).exists?
  end

  # Services to hand out, by kind, shuffled the same way every run.
  def pick_services
    with_allocation = live.joins(:service_definition).where("service_definitions.paid_sessions > 0").includes(:service_definition)
    this_month = @today.all_month
    next_month = @today.next_month.all_month
    ending = with_allocation.where(expire_date: this_month.first..next_month.last).order(:id).to_a
    renewed, unrenewed = ending.partition { |s| renewed?(s) }
    {
      suspended: live.stopped.where(start_date: ..(@today - 7)).order(:id).to_a.shuffle(random: @rng),
      running: with_allocation.active.where(start_date: ..(@today - 45), expire_date: (@today + 45)..).order(:id).to_a.shuffle(random: @rng),
      renewed: renewed.shuffle(random: @rng),
      unrenewed: unrenewed.shuffle(random: @rng)
    }
  end

  def seed_trainer(user, index, picks)
    # One or two suspended services, and four running ones: two on pace, two behind.
    picks[:suspended].shift(1 + (index % 2)).each { |s| seance(user, s, s.start_date + 7) }
    running = picks[:running].shift(4)
    running.zip([ 1.0, 0.95, 0.5, 0.3 ]).each { |s, pace| paced(user, s, pace) }
    # A -24h this month, for the -24h column.
    seance(user, running.first, @today.beginning_of_month, outcome: :moins24) if running.first
    # Services ending this month or next: one renewed (while there are some left), one or two not.
    (picks[:renewed].shift(1) + picks[:unrenewed].shift(1 + (index % 2))).each { |s| paced(user, s, 0.9) }
    consultations(user, picks)
  end

  # Séances spread from the start to today, `pace` of what the time gone would need.
  def paced(user, service, pace)
    allowed = service.service_definition.paid_sessions.to_f
    last_day = [ @today, service.expire_date ].min
    elapsed = ((last_day - service.start_date).to_f / (service.expire_date - service.start_date)).clamp(0.0, 1.0)
    count = [ (allowed * elapsed * pace).floor, 1 ].max
    span = [ (last_day - service.start_date).to_i, 1 ].max
    count.times { |k| seance(user, service, service.start_date + (span * (k + 1) / count)) }
  end

  # A present séance mostly; now and then an absence or a -24h.
  def seance(user, service, day, outcome: nil)
    at = Time.zone.local(day.year, day.month, day.day, @rng.rand(7..19), [ 0, 30 ].sample(random: @rng))
    roll = outcome == :moins24 ? 0.1 : @rng.rand
    type, present = if roll < 0.08 then [ 1, false ] elsif roll < 0.16 then [ 0, false ] else [ 0, true ] end
    @sessions << {
      user_id: user.id, created_by_id: user.id, fliip_service_id: service.id, fliip_user_id: service.fliip_user_id,
      session_type: type, present: present, duration: 1.0, occurred_at: at,
      confirmed: day < @today - 21, note: SEED_NOTE, created_at: at, updated_at: at
    }
  end

  # Three consultations this month, the first sold (linked to a service).
  def consultations(user, picks)
    sold_to = picks[:running].shift
    3.times do |i|
      day = @today.beginning_of_month + @rng.rand(0..[ @today.day - 1, 0 ].max)
      at = Time.zone.local(day.year, day.month, day.day, @rng.rand(8..19), 0)
      @consultations << {
        user_id: user.id, created_by_id: user.id, first_name: %w[Camille Maxime Élodie][i], last_name: %w[Tremblay Gagnon Côté][i],
        phone_number: "514-555-01#{user.id % 10}#{i}", present: i != 2, confirmed: false, occurred_at: at,
        fliip_service_id: (sold_to.id if i.zero? && sold_to), fliip_user_id: (sold_to.fliip_user_id if i.zero? && sold_to),
        note: SEED_NOTE, created_at: at, updated_at: at
      }
    end
  end
end

SeedSupport.step("Personnel") { PersonnelSeed.run }
