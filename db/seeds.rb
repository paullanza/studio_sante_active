# Sample data for the dev accounts, on top of the clients and services synced
# from Fliip. Render runs this file on every deploy, so outside development it
# does nothing.
#
# Each step lives in db/seeds/ and runs in the order below, which matters:
# later steps build on earlier ones. Every step is idempotent: a second run
# changes nothing, and a later one adds what new pay periods call for. Each
# file's header says how to remove what it wrote.
#
# Run some steps on their own by name, still in this order:
#
#   SEED_STEPS=confirmations bin/rails db:seed
#   SEED_STEPS=confirmations,absence_order bin/rails db:seed
#
# A step on its own expects the data of the steps before it from an earlier
# run, and skips what it can't build without it.

return unless Rails.env.development?

SEED_STEPS = %w[
  super_admin
  development
  personnel
  allocations
  semi_prive
  timesheet
  timesheet_entries
  timesheet_staff
  confirmations
  consultation_durations
  ninety_minutes
  timesheet_statuses
  timesheet_corrections
  timesheet_automatic_corrections
  absence_order
].freeze

requested = ENV["SEED_STEPS"].to_s.split(",").map(&:strip).compact_blank
unknown = requested - SEED_STEPS
abort "Unknown seed step: #{unknown.join(", ")}. The steps are: #{SEED_STEPS.join(", ")}." if unknown.any?
steps = requested.any? ? SEED_STEPS & requested : SEED_STEPS

load Rails.root.join("db/seeds/support.rb")

puts "Seeding #{ActiveRecord::Base.connection_db_config.database}"
steps.each { |step| load Rails.root.join("db/seeds/#{step}.rb") }

SeedSupport.summary
