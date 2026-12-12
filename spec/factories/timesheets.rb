FactoryBot.define do
  factory :timesheet do
    user
    starts_on { PayPeriod::FIRST_KEPT }
  end
end
