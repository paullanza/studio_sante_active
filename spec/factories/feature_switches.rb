FactoryBot.define do
  factory :feature_switch do
    name { "timesheet" }
    enabled_at { nil }

    trait :on do
      enabled_at { Time.current }
    end
  end
end
