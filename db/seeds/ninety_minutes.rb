# Development only (db/seeds.rb loads it in development, never on Render):
# a client with two services on allocation 1690, one 90-minute séance
# (ENG-240). The first is left free to book on « Saisir », where « Durée »
# shows only « 1 h 30 »; the second has a 1 h 30 séance by c@c.c on her
# « Feuille de temps », counted 1,5 h under Services spéciaux. Search for the
# client by name (the seed prints it). A third service, from the first kept
# period, holds a 1 h 30 séance by c@c.c in the period before the current one
# (ENG-242). Idempotent: keyed by purchase ids Fliip doesn't use. Remove with:
#   services = FliipService.where(remote_purchase_id: NINETY_MINUTES_SEED_PURCHASES + [ NINETY_MINUTES_PAST_PURCHASE ])
#   Session.where(fliip_service: services).delete_all
#   services.delete_all
NINETY_MINUTES_SEED_PURCHASES = [ 990_201, 990_202 ].freeze
NINETY_MINUTES_PAST_PURCHASE = 990_203
NINETY_MINUTES_SEED_NOTE = "[seed 90 min]".freeze

SeedSupport.step("90-minute séances") do
  definition = ServiceDefinition.find_or_create_by!(service_id: 1690) do |d|
    d.assign_attributes(service_name: "Conception de programme et démonstration (90 min.)", paid_sessions: 1.5,
                        free_sessions: 0, pay_category: :services_speciaux)
  end

  if FliipService.exists?(remote_purchase_id: NINETY_MINUTES_SEED_PURCHASES)
    SeedSupport.note "Already there"
  elsif !definition.ninety_minutes?
    SeedSupport.note "Skipped, 1690's allocation is #{definition.paid_sessions.inspect} (run db:migrate)"
  else
    taken = FliipService.where(service_id: definition.service_id).select(:fliip_user_id)
    client = FliipUser.where(missing_from_fliip_at: nil).where(user_role: [ nil, "", "user" ])
                      .where.not(id: taken).where.not(user_firstname: [ nil, "" ]).order(:id).first
    trainer = User.find_by(email: "c@c.c")

    if client.nil? || trainer.nil?
      SeedSupport.note "Skipped, no client or no c@c.c"
    else
      services = NINETY_MINUTES_SEED_PURCHASES.map do |purchase_id|
        FliipService.create!(fliip_user: client, remote_purchase_id: purchase_id, service_id: definition.service_id,
                             service_name: definition.service_name, purchase_status: "A",
                             purchase_date: 7.days.ago, start_date: 7.days.ago.to_date, expire_date: 60.days.from_now.to_date)
      end

      # In the period « Feuille de temps » opens on, like db/seeds/timesheet.rb.
      day = Timesheet.default_period.starts_on + 1
      at = Time.zone.local(day.year, day.month, day.day, 14, 0)
      Session.insert_all!([ { user_id: trainer.id, created_by_id: trainer.id, fliip_service_id: services.last.id,
                              fliip_user_id: client.id, session_type: 0, present: true, duration: Session::NINETY_MINUTES,
                              occurred_at: at, confirmed: false, note: NINETY_MINUTES_SEED_NOTE, created_at: Time.current,
                              updated_at: Time.current } ])
      SeedSupport.note "2 services on 1690 for #{client.full_name}, a 1 h 30 séance by #{trainer.email} on #{day}"
    end
  end

  # The 1 h 30 séance in a past period, on its own service so the two above
  # keep their allowance.
  past_period = Timesheet.periods.second
  past_client = FliipService.where(remote_purchase_id: NINETY_MINUTES_SEED_PURCHASES).first&.fliip_user
  past_trainer = User.find_by(email: "c@c.c")

  if FliipService.exists?(remote_purchase_id: NINETY_MINUTES_PAST_PURCHASE)
    SeedSupport.note "Past period: already there"
  elsif past_period.nil? || past_client.nil? || past_trainer.nil? || !definition.ninety_minutes?
    SeedSupport.note "Past period: skipped, no past period, client or c@c.c"
  else
    first_day = Timesheet.first_period.starts_on
    service = FliipService.create!(fliip_user: past_client, remote_purchase_id: NINETY_MINUTES_PAST_PURCHASE,
                                   service_id: definition.service_id, service_name: definition.service_name,
                                   purchase_status: "A", purchase_date: first_day.in_time_zone, start_date: first_day,
                                   expire_date: 60.days.from_now.to_date)
    at = SeedSupport.at(past_period, 3, 14)
    Session.insert_all!([ { user_id: past_trainer.id, created_by_id: past_trainer.id, fliip_service_id: service.id,
                            fliip_user_id: past_client.id, session_type: 0, present: true, duration: Session::NINETY_MINUTES,
                            occurred_at: at, confirmed: true, confirmed_at: Time.current, note: NINETY_MINUTES_SEED_NOTE,
                            created_at: Time.current, updated_at: Time.current } ])
    SeedSupport.note "Past period: a 1 h 30 séance by #{past_trainer.email} on #{at.to_date}"
  end
end
