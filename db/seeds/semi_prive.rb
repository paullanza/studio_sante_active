# Development only (db/seeds.rb loads it in development, never on Render):
# four clients each holding a bookable semi-privé service, so a semi-privé
# group can be booked on « Saisir » (ENG-181). Search for them by name (the
# seed prints them). The services are on the first semi-privé allocation with
# séances (db/seeds/allocations.rb makes one on a fresh database).
# Idempotent: keyed by purchase ids Fliip doesn't use. Remove with:
#   services = FliipService.where(remote_purchase_id: SEMI_PRIVE_SEED_PURCHASES)
#   SemiPriveGroup.where(id: Session.where(fliip_service: services).select(:semi_prive_group_id)).destroy_all
#   Session.where(fliip_service: services).delete_all
#   services.delete_all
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

  # From a week ago, or from the first kept period when that is earlier, so
  # the past timesheets' groups (db/seeds/timesheet.rb) fall in the service.
  start = [ 7.days.ago.to_date, Timesheet.first_period.starts_on ].min
  clients.zip(SEMI_PRIVE_SEED_PURCHASES).each do |client, purchase_id|
    FliipService.create!(fliip_user: client, remote_purchase_id: purchase_id, service_id: definition.service_id,
                         service_name: definition.service_name, purchase_status: "A",
                         purchase_date: start.in_time_zone, start_date: start, expire_date: 90.days.from_now.to_date)
  end
  puts "Semi-privé seed: #{definition.service_name} for #{clients.map(&:full_name).join(', ')}"
end

# A semi-privé of 3 of those clients, logged by c@c.c (an employee) yesterday
# at 10:00, so a group can be edited or taken apart from Saisir or the
# Service page (ENG-78). Idempotent: skipped once any of those services has a
# group.
seed_services = FliipService.where(remote_purchase_id: SEMI_PRIVE_SEED_PURCHASES).order(:remote_purchase_id).first(3)
trainer = User.find_by(email: "c@c.c")

if Session.where(fliip_service: seed_services).where.not(semi_prive_group_id: nil).exists?
  puts "Semi-privé group seed: already there"
elsif trainer.nil? || seed_services.size < 3
  puts "Semi-privé group seed: skipped, no c@c.c or fewer than 3 seeded services"
else
  template = Session.new(user: trainer, created_by: trainer, occurred_at: 1.day.ago.change(hour: 10), duration: 1.0, present: true)
  group = SemiPriveGroup.build_from(template, seed_services.map { |s| { fliip_user_id: s.fliip_user_id, fliip_service_id: s.id } })
  if group.save
    puts "Semi-privé group seed: #{group.sessions.size} séances for #{trainer.email}"
  else
    puts "Semi-privé group seed: not saved (#{group.sessions.flat_map { |s| s.errors.full_messages }.uniq.join(', ')})"
  end
end
