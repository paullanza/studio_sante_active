FactoryBot.define do
  factory :consultation do
    user
    first_name   { Faker::Name.first_name }
    last_name    { Faker::Name.last_name }
    phone_number { "514555#{rand(1000..9999)}" }
    present      { true }
    occurred_at  { 1.day.ago }

    trait :no_purchase do
      no_purchase_at { Time.current }
      no_purchase_by { association :user, :admin }
    end
  end
end
