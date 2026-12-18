FactoryBot.define do
  factory :timesheet_note do
    timesheet
    author { timesheet.user }
    day { timesheet.starts_on }
    body { "Formation CEG en après-midi" }

    trait :edited do
      editor { author }
      edited_at { Time.current }
    end
  end
end
