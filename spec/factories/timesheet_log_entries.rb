# A manager's change to someone else's entered hours.
FactoryBot.define do
  factory :timesheet_log_entry do
    timesheet
    author factory: %i[user manager]
    kind { "hours" }
    day { timesheet.starts_on }
    column { "admin" }
    before { "0.0" }
    after { "1.5" }

    trait :note_added do
      kind { "note_added" }
      column { nil }
      before { nil }
      after { "Formation CEG" }
    end

    # The app closing it (no author: « Automatique »).
    trait :status do
      kind { "status" }
      author { nil }
      day { nil }
      column { nil }
      add_attribute(:before) { "ouverte" }
      add_attribute(:after) { "fermee" }
    end
  end
end
