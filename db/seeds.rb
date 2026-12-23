# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

# Example:

#   ["Action", "Comedy", "Drama", "Horror"].each do |genre_name|
#     MovieGenre.find_or_create_by!(name: genre_name)
#   end


# puts "⏳ Clearing existing SignupCodes and Users..."
# SignupCode.delete_all
# User.delete_all
# puts "✅ Cleared database."

# puts "🛠 Seeding data..."

# # --- Admin ---
# admin_code = SignupCode.create!
# admin = User.create!(
#   first_name:         "Paul",
#   last_name:          "Lanza",
#   phone:              "4380000001",
#   address:            "123 Main St, Montréal, QC",
#   birthday:           Date.new(1990, 6, 26),
#   email:              "a@a.a",
#   password:           "aaaa1111",
#   signup_code_token:  admin_code.code,
#   role:               :admin
# )
# puts "  • Created Admin: #{admin.first_name} #{admin.last_name} (#{admin.email})"
# # User.first.update!(role: :super_admin)

# # --- Manager ---
# manager_code = SignupCode.create!
# manager = User.create!(
#   first_name:         "Roxanne",
#   last_name:          "Dubuc Duval",
#   phone:              "4380000002",
#   address:            "456 Elm St, Montréal, QC",
#   birthday:           Date.new(1991, 10, 8),
#   email:              "b@b.b",
#   password:           "aaaa1111",
#   signup_code_token:  manager_code.code,
#   role:               :manager
# )
# puts "  • Created Manager: #{manager.first_name} #{manager.last_name} (#{manager.email})"

# # --- Employees ---
# [
#   { first_name: "Alex",        last_name: "Parisien",    phone: "4380000003", email: "c@c.c", birth: Date.new(1995, 5, 15) },
#   { first_name: "Billy-Jean",  last_name: "Chim",        phone: "4380000004", email: "d@d.d", birth: Date.new(1992, 12, 20) },
#   { first_name: "Valérie",     last_name: "Niro",        phone: "4380000005", email: "e@e.e", birth: Date.new(1993, 3, 10) }
# ].each_with_index do |attrs, idx|
#   code  = SignupCode.create!
#   user  = User.create!(
#     first_name:         attrs[:first_name],
#     last_name:          attrs[:last_name],
#     phone:              attrs[:phone],
#     address:            "#{700 + idx} Sample St, Montréal, QC",
#     birthday:           attrs[:birth],
#     email:              attrs[:email],
#     password:           "aaaa1111",
#     signup_code_token:  code.code,
#     role:               :employee
#   )
#   puts "  • Created Employee: #{user.first_name} #{user.last_name} (#{user.email})"
# end

# puts "🎉 Seeding complete!"
# puts "   → Users:        #{User.count}"
# puts "   → SignupCodes:  #{SignupCode.count}"

# puts "Seeding consultations..."

# users = User.limit(5)
# first_names = %w[Alexis Camille Maxime Chloé Philippe Élodie Julien Marie]
# last_names  = %w[Tremblay Gagnon Côté Bouchard Lavoie Morin Fortin Leblanc]
# notes       = [
#   "Première rencontre",
#   "Suivi de progression",
#   "Révision des objectifs",
#   "Bilan mensuel",
#   "Consultation de reprise",
#   "Séance d’évaluation",
#   nil
# ]

# users.each do |user|
#   count = rand(10..15)
#   count.times do
#     fname = first_names.sample
#     lname = last_names.sample

#     # Random date/time between 60 days ago and 15 days in the future
#     date  = Date.today - rand(0..75) + rand(0..15)
#     hour  = rand(8..20)
#     minute = [0, 15, 30, 45].sample
#     occurred_at = Time.zone.local(date.year, date.month, date.day, hour, minute)

#     Consultation.create!(
#       user_id: user.id,
#       created_by_id: user.id,
#       first_name: fname,
#       last_name: lname,
#       email: "#{fname.downcase}.#{lname.downcase}@exemple.com",
#       phone_number: "514-#{rand(100..999)}-#{rand(1000..9999)}",
#       occurred_at: occurred_at,
#       confirmed: [true, false].sample,
#       confirmed_at: (rand < 0.4 ? Time.zone.now - rand(1..10).days : nil),
#       present: [true, false].sample,
#       note: notes.sample
#     )
#   end
#   puts "→ Created #{count} consultations for #{user.full_name}"
# end

# puts "✅ Consultations seeded successfully."

# Sample data for the dev accounts. Render runs this file on every deploy, so
# anything that isn't for production stays behind this guard.
# f@f.f, a super admin dev account.
load Rails.root.join("db/seeds/super_admin.rb") if Rails.env.development?
load Rails.root.join("db/seeds/development.rb") if Rails.env.development?
load Rails.root.join("db/seeds/personnel.rb") if Rails.env.development?
load Rails.root.join("db/seeds/allocations.rb") if Rails.env.development?
load Rails.root.join("db/seeds/semi_prive.rb") if Rails.env.development?
# Feature switches on, and séances for « Feuille de temps ». Never in
# production: Paul turns each switch on there from the console.
load Rails.root.join("db/seeds/timesheet.rb") if Rails.env.development?
# Entered hours on the dev staff's « Feuille de temps » in every kept period.
load Rails.root.join("db/seeds/timesheet_entries.rb") if Rails.env.development?
# Séances for b@b.b, d@d.d and e@e.e, and a logged note by b@b.b on c@c.c's
# timesheet, for « Feuilles de temps ».
load Rails.root.join("db/seeds/timesheet_staff.rb") if Rails.env.development?
# Unconfirmed séances, a semi-privé and consultations in the current pay
# period, for « Confirmations ».
load Rails.root.join("db/seeds/confirmations.rb") if Rails.env.development?
# A 30-minute consultation for c@c.c in the current pay period.
load Rails.root.join("db/seeds/consultation_durations.rb") if Rails.env.development?
# A client on allocation 1690 (90-minute séances), and a 1 h 30 séance on c@c.c's timesheet.
load Rails.root.join("db/seeds/ninety_minutes.rb") if Rails.env.development?
# Timesheet statuses by the age of the period: the current one Ouverte, the one
# before Fermée, older ones (and always the oldest) Transmise, and a super admin change.
load Rails.root.join("db/seeds/timesheet_statuses.rb") if Rails.env.development?
# Hours corrections (« Ajustements ») on c@c.c's timesheets: the current one
# (by c@c.c and a@a.a), the newest Fermée or Vérifiée one (a@a.a) and the
# newest Transmise one (f@f.f), each skipped when there is none.
load Rails.root.join("db/seeds/timesheet_corrections.rb") if Rails.env.development?
# Automatic hours corrections on c@c.c's current timesheet, from a séance and
# a consultation logged late on the newest Transmise one.
load Rails.root.join("db/seeds/timesheet_automatic_corrections.rb") if Rails.env.development?
# Last: the seeded séances' absences in date order, Absence while the service
# has any left, then -24h.
load Rails.root.join("db/seeds/absence_order.rb") if Rails.env.development?
