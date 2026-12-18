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

    # One 90-minute séance, like 1690 (ServiceDefinition#ninety_minutes?).
    trait :ninety_minutes do
      service_name  { "Conception de programme et démonstration (90 min.)" }
      paid_sessions { 1.5 }
      free_sessions { 0 }
      pay_category  { :services_speciaux }
    end
  end
end
