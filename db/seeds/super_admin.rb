# Development only (db/seeds.rb loads it in development, never on Render):
# f@f.f, a super admin dev account (password aaaa1111), for what only super
# admins do, such as changing a Transmise timesheet (ENG-230). Created through
# a signup code like any account. Idempotent: an existing f@f.f is left
# alone. Undo with:
#   User.find_by(email: "f@f.f")&.destroy
module SuperAdminSeed
  EMAIL = "f@f.f".freeze

  module_function

  def run
    return SeedSupport.note("#{EMAIL} already there") if User.exists?(email: EMAIL)

    code = SignupCode.create!
    User.create!(email: EMAIL, password: "aaaa1111", first_name: "Fanny", last_name: "Superadmin",
                 phone: "4380000006", address: "4669 Rue De Brébeuf, Montréal, Québec H2J 3L2, Canada",
                 birthday: Date.new(1990, 1, 1), role: :super_admin, signup_code_token: code.code)
    SeedSupport.note "#{EMAIL} (super admin) created"
  end
end

SeedSupport.step("Super admin account") { SuperAdminSeed.run }
