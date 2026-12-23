# Development only (db/seeds.rb loads it in development, never on Render):
# séances on the dev accounts' services, so the dashboard has services
# behind, ending, quiet and nearly used up to show. Idempotent: it does
# nothing once its séances exist. Every séance it writes carries SEED_NOTE,
# so they can be removed:
#   Session.where(note: "[seed dashboard]").delete_all
SEED_NOTE = "[seed dashboard]".freeze

SeedSupport.step("Dashboard séances") do
  if Session.exists?(note: SEED_NOTE)
    SeedSupport.note "Already there"
  else
    rng = Random.new(212)
    today = Date.current
    trainers = User.where(email: %w[a@a.a b@b.b c@c.c d@d.d e@e.e]).index_by(&:email)

    services = FliipService.active.present_in_fliip.where.not(start_date: nil, expire_date: nil)
                           .where(start_date: ..(today - 30))
                           .joins(:service_definition).where("service_definitions.paid_sessions > 0")
                           .includes(:service_definition).order(:id).to_a.shuffle(random: rng)
    ended = services.select { |s| s.expire_date < today }
    ending = services.select { |s| s.expire_date.between?(today, today + 30) }
    others = services - ended - ending

    # The share of the expected séances each service reaches: 1.0 is on time,
    # under 0.85 shows as behind. Every list mixes ended, ending and later services.
    paces = [ 1.0, 0.6, 0.95, 1.0, 0.45, 1.05, 0.8, 1.0, 0.7, 1.0 ]
    rows = []

    trainers.each_value do |user|
      mine = ended.shift(1) + ending.shift(3) + others.shift(8)
      mine.each_with_index do |service, i|
        allowed = service.service_definition.paid_sessions.to_f
        elapsed = ((today - service.start_date).to_f / (service.expire_date - service.start_date)).clamp(0.0, 1.0)
        target = (allowed * elapsed * paces[i % paces.size]).floor
        target = (allowed - 1).floor if i == 5 # nearly used up
        target = [ target, 1 ].max

        # Every fourth service has been quiet for a few weeks.
        last_day = (i % 4 == 3) ? today - rng.rand(20..35) : today - rng.rand(0..5)
        last_day = [ last_day, service.expire_date ].min
        span = [ (last_day - service.start_date).to_i, 1 ].max

        target.times do |k|
          day = service.start_date + (span * (k + 1) / target)
          at = Time.zone.local(day.year, day.month, day.day, rng.rand(7..19), [ 0, 30 ].sample(random: rng))
          absent = rng.rand < 0.08
          rows << {
            user_id: user.id, created_by_id: user.id, fliip_service_id: service.id, fliip_user_id: service.fliip_user_id,
            session_type: (absent && k.even? ? 1 : 0), present: !absent, duration: 1.0, occurred_at: at,
            confirmed: day < today - 21, note: SEED_NOTE, created_at: at, updated_at: at
          }
        end
      end
    end

    SeedSupport.insert_rows(Session, rows)
    SeedSupport.note "#{rows.size} séances for #{trainers.size} dev accounts"
  end
end

# Synchronisation Fliip (ENG-215): development runs jobs with the async
# adapter, so Solid Queue's tables stay empty and the page would have nothing
# to show. One hourly sync that finished and one nightly sync that failed.
# Inserted without callbacks, finished or failed only: a ready row would make
# the Solid Queue worker inside Puma run a real Fliip sync. Remove with:
#   SolidQueue::Job.where(active_job_id: SYNC_SEED_IDS.values).destroy_all
SYNC_SEED_IDS = { FliipRecentSyncJob => "seed-sync-recent", FliipFullSyncJob => "seed-sync-full" }.freeze

SeedSupport.step("Fliip syncs") do
  if SolidQueue::Job.exists?(active_job_id: SYNC_SEED_IDS.values)
    SeedSupport.note "Already there"
  else
    seed_job = lambda do |job_class, created_at, finished_at|
      active_job = job_class.new
      active_job.job_id = SYNC_SEED_IDS.fetch(job_class)
      payload = active_job.serialize.merge("enqueued_at" => created_at.iso8601(9))
      SolidQueue::Job.insert!({ queue_name: active_job.queue_name, class_name: job_class.name,
                                arguments: payload, active_job_id: active_job.job_id,
                                concurrency_key: "fliip_sync", scheduled_at: created_at,
                                finished_at: finished_at, created_at: created_at, updated_at: finished_at || created_at },
                              returning: :id).first["id"]
    end

    hour = Time.current.beginning_of_hour
    seed_job.call(FliipRecentSyncJob, hour + 5.minutes - 1.hour, hour + 7.minutes - 1.hour)

    night = Time.current.beginning_of_day
    failed_id = seed_job.call(FliipFullSyncJob, night, nil)
    SolidQueue::FailedExecution.insert!({
      job_id: failed_id, created_at: night + 38.minutes,
      error: { exception_class: "FliipApi::PartialSync",
               message: "#<struct created=0, updated=12, unchanged=2140, flagged=3, failed=2>: 4821: FliipApi::Unavailable; 5102: FliipApi::Unavailable",
               backtrace: [] }
    })
    SeedSupport.note "A finished hourly sync and a failed nightly sync"
  end
end
