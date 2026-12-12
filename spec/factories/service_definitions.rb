FactoryBot.define do
  factory :service_definition do
    sequence(:service_id) { |n| 500 + n }
    service_name  { "Entraînement privé" }
    paid_sessions { 10 }
    free_sessions { 2 }
    pay_category  { :entrainement_prive }

    trait :semi_prive do
      service_name { "Ent. semi-privé" }
      pay_category { :semi_prive }
    end
  end
end
