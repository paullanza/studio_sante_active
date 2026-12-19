FactoryBot.define do
  factory :timesheet_saved_figure do
    timesheet
    worked_on { PayPeriod::FIRST_KEPT }
    column { "prive_present" }
    hours { 1 }
  end
end
