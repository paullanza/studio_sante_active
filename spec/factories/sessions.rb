FactoryBot.define do
  factory :session do
    user
    fliip_service
    fliip_user  { fliip_service.fliip_user }
    occurred_at { Time.current.change(min: 0) }
    present     { true }
    duration    { 1.0 }

    # A séance logged before semi-privé groups existed (ENG-181): on a
    # semi-privé service, outside any group, which booking now refuses. Runs
    # the usual checks (they choose the outcome), lets only that refusal
    # through, and saves.
    trait :before_groups do
      to_create do |session|
        session.validate
        others = session.errors.reject { |error| error.type == :semi_prive_alone }
        raise ActiveRecord::RecordInvalid, session if others.any?

        session.save!(validate: false)
      end
    end
  end
end
