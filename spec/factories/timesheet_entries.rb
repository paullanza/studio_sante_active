# Entered hours on the timesheet's first day. That day must have happened:
# build them with the clock in or after the timesheet's period (travel_to).
FactoryBot.define do
  factory :timesheet_entry do
    timesheet
    worked_on { timesheet.starts_on }
    column { "admin" }
    hours { 1.5 }
  end
end
