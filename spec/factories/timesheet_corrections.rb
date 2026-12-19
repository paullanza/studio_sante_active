# An hours correction by the timesheet's owner: 1,5 h of CEG for a day worked
# the week before the timesheet's period.
FactoryBot.define do
  factory :timesheet_correction do
    timesheet
    author { timesheet.user }
    worked_on { timesheet.starts_on - 7 }
    column { "ceg" }
    hours { 1.5 }
    note { "Cours de CEG oublié" }

    # An admin's correction on a computed column, taking hours off.
    trait :computed do
      author factory: %i[user admin]
      column { "prive_present" }
      hours { -1 }
      note { "Séance comptée deux fois" }
    end

    # An automatic correction (ADR 0004): no author, made for a Transmise
    # timesheet of the period before, linked to the séance behind it.
    trait :automatic do
      timesheet { association :timesheet, starts_on: PayPeriod::FIRST_KEPT + PayPeriod::LENGTH }
      author { nil }
      transmitted_timesheet do
        Timesheet.for(timesheet.user, timesheet.period.previous).tap do |transmitted|
          transmitted.update_columns(status: Timesheet.statuses[:transmise])
        end
      end
      source { association :session, user: timesheet.user }
      column { "prive_present" }
      hours { 1 }
      worked_on { transmitted_timesheet.starts_on + 1 }
      note { "Séance du 21 déc. enregistrée après transmission" }
    end
  end
end
