FactoryBot.define do
  # A semi-privé of `size` clients, each on their own semi-privé service, with
  # one trainer, time, duration and presence.
  factory :semi_prive_group do
    transient do
      size        { 2 }
      trainer     { association :user }
      occurred_at { Time.current.change(min: 0) }
      present     { true }
    end

    after(:build) do |group, context|
      definition = create(:service_definition, :semi_prive)
      context.size.times do
        service = create(:fliip_service, service_definition: definition)
        group.sessions.build(fliip_user: service.fliip_user, fliip_service: service, user: context.trainer,
                             created_by: context.trainer, occurred_at: context.occurred_at, duration: 1.0,
                             present: context.present)
      end
    end
  end
end
