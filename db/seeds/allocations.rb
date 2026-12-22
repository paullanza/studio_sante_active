# Development only (db/seeds.rb loads it in development, never on Render):
# allocations in every pay category, plus one new kind of service from Fliip
# still « à définir » (no counts, no category), so the Allocations page has
# something in each state. A copy of the dev data already has categories from
# the pre-fill migration; this only fills the gaps of a fresh database.
# It also gives one client a service on an allocation « à définir », so Saisir
# and the Service page show the « contactez un administrateur » reason to
# non-admins. Idempotent: keyed by DefIDs and a purchase id Fliip doesn't use.
# Remove with:
#   FliipService.where(remote_purchase_id: ALLOCATION_SEED_SERVICE).delete_all
#   ServiceDefinition.where(service_id: ALLOCATION_SEEDS.keys + [ ALLOCATION_SEED_TO_DEFINE, ALLOCATION_SEED_SERVICE ]).delete_all
ALLOCATION_SEEDS = {
  990_001 => [ "Ent. privé - 3 mois - 1x/sem. [seed]", :entrainement_prive ],
  990_002 => [ "Ent. semi-privé - 3 mois - 1x/sem. [seed]", :semi_prive ],
  990_003 => [ "Pilates sur appareils - 10 visites [seed]", :services_speciaux ]
}.freeze
ALLOCATION_SEED_TO_DEFINE = 990_004
ALLOCATION_SEED_SERVICE = 990_005

SeedSupport.step("Allocations") do
  ALLOCATION_SEEDS.each do |service_id, (name, category)|
    next if ServiceDefinition.where(pay_category: category).exists?

    ServiceDefinition.find_or_create_by!(service_id: service_id) do |definition|
      definition.assign_attributes(service_name: name, paid_sessions: 12, free_sessions: 1, pay_category: category)
      SeedSupport.note "#{name} created"
    end
  end

  unless ServiceDefinition.where(paid_sessions: nil, free_sessions: nil, pay_category: nil).exists?
    ServiceDefinition.find_or_create_by!(service_id: ALLOCATION_SEED_TO_DEFINE) do |definition|
      definition.service_name = "Boxe - 3 mois - 1x/sem. [seed]"
      SeedSupport.note "#{definition.service_name} created, « à définir »"
    end
  end

  unless FliipService.exists?(remote_purchase_id: ALLOCATION_SEED_SERVICE)
    client = FliipService.active.present_in_fliip.order(:id).first&.fliip_user
    if client
      ServiceDefinition.find_or_create_by!(service_id: ALLOCATION_SEED_SERVICE) do |definition|
        definition.service_name = "Kinésiologie - 10 visites [seed]"
      end
      FliipService.create!(fliip_user: client, remote_purchase_id: ALLOCATION_SEED_SERVICE, service_id: ALLOCATION_SEED_SERVICE,
                           service_name: "Kinésiologie - 10 visites [seed]", purchase_status: "A",
                           purchase_date: 3.days.ago, start_date: 3.days.ago.to_date, expire_date: 90.days.from_now.to_date)
      SeedSupport.note "Kinésiologie - 10 visites [seed], « à définir », for #{client.full_name}"
    end
  end

  SeedSupport.note "Now: " + ServiceDefinition.group(:pay_category).count.map { |category, count| "#{category || 'à définir'} #{count}" }.join(", ")
end
