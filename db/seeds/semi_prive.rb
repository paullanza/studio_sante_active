# Development only (db/seeds.rb loads it in development, never on Render):
# four clients each holding a bookable semi-privé service, so a semi-privé
# group can be booked on « Saisir » (ENG-181). Search for them by name (the
# seed prints them). The services are on the first semi-privé allocation with
# séances (db/seeds/allocations.rb makes one on a fresh database).
# Idempotent: keyed by purchase ids Fliip doesn't use. Remove with:
#   FliipService.where(remote_purchase_id: SEMI_PRIVE_SEED_PURCHASES).delete_all
SEMI_PRIVE_SEED_PURCHASES = (990_101..990_104).to_a.freeze

definition = ServiceDefinition.semi_prive.where("paid_sessions > 0").where.not(free_sessions: nil).order(:service_id).first

if FliipService.exists?(remote_purchase_id: SEMI_PRIVE_SEED_PURCHASES)
  puts "Semi-privé seed: already there"
elsif definition.nil?
  puts "Semi-privé seed: skipped, no semi-privé allocation with séances"
else
  taken = FliipService.where(service_id: definition.service_id).select(:fliip_user_id)
  clients = FliipUser.where(missing_from_fliip_at: nil).where(user_role: [ nil, "", "user" ])
                     .where.not(id: taken).where.not(user_firstname: [ nil, "" ])
                     .order(:id).limit(SEMI_PRIVE_SEED_PURCHASES.size).to_a

  clients.zip(SEMI_PRIVE_SEED_PURCHASES).each do |client, purchase_id|
    FliipService.create!(fliip_user: client, remote_purchase_id: purchase_id, service_id: definition.service_id,
                         service_name: definition.service_name, purchase_status: "A",
                         purchase_date: 7.days.ago, start_date: 7.days.ago.to_date, expire_date: 90.days.from_now.to_date)
  end
  puts "Semi-privé seed: #{definition.service_name} for #{clients.map(&:full_name).join(', ')}"
end
