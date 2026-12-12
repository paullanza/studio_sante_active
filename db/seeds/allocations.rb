# Development only (db/seeds.rb loads it in development, never on Render):
# allocations in every pay category, plus one new kind of service from Fliip
# still « à définir » (no counts, no category), so the Allocations page has
# something in each state. A copy of the dev data already has categories from
# the pre-fill migration; this only fills the gaps of a fresh database.
# Idempotent: keyed by DefIDs Fliip doesn't use. Remove with:
#   ServiceDefinition.where(service_id: ALLOCATION_SEEDS.keys + [ ALLOCATION_SEED_TO_DEFINE ]).delete_all
ALLOCATION_SEEDS = {
  990_001 => [ "Ent. privé - 3 mois - 1x/sem. [seed]", :entrainement_prive ],
  990_002 => [ "Ent. semi-privé - 3 mois - 1x/sem. [seed]", :semi_prive ],
  990_003 => [ "Pilates sur appareils - 10 visites [seed]", :services_speciaux ]
}.freeze
ALLOCATION_SEED_TO_DEFINE = 990_004

ALLOCATION_SEEDS.each do |service_id, (name, category)|
  next if ServiceDefinition.where(pay_category: category).exists?

  ServiceDefinition.find_or_create_by!(service_id: service_id) do |definition|
    definition.assign_attributes(service_name: name, paid_sessions: 12, free_sessions: 1, pay_category: category)
  end
end

unless ServiceDefinition.where(paid_sessions: nil, free_sessions: nil, pay_category: nil).exists?
  ServiceDefinition.find_or_create_by!(service_id: ALLOCATION_SEED_TO_DEFINE) do |definition|
    definition.service_name = "Boxe - 3 mois - 1x/sem. [seed]"
  end
end

puts "Allocations seed: #{ServiceDefinition.group(:pay_category).count.transform_keys { |k| k || 'à définir' }.inspect}"
