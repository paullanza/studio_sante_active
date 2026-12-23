# 6. Employment periods, not the account's status, say who works here

Status: accepted (2026-12-22)

The app becomes the record of everyone who works or has worked at the studio. There is one record per person, on the staff account (`User`), and past staff keep theirs without access. Employment is its own dated list, one row per stay, and it alone decides who can sign in: the `active` flag and `deactivated_at` are removed. Existing accounts get a period from their history when this ships, so nobody is left without one.

Timesheets follow employment: everyone employed during a pay period has one. Access ends by itself when the timesheet for the period holding the last day closes, so the person can still enter their last hours, and comes back on the first day of a new period. « Désactiver le compte » ends the period and access at once. Dates that would leave logged work outside someone's employment are refused, so the two can't contradict each other.

Postes and pay rates are dated rows too, one per change, so the history is the data. They end with the employment period, and someone who comes back gets new ones. The app records rates; it doesn't calculate pay.

## Considered options

- **Keep using `active` and `deactivated_at`.** The date is when someone clicked a button, not the last day worked, and reactivation clears it.
- **Keep `active` beside employment periods.** Two things would say whether someone can sign in, and they would drift apart.
- **A separate employee table beside `User`.** Every séance, consultation and timesheet already belongs to a `User`, and each person would have two records to keep in step.
- **One row holding all six rates.** A raise in one category would copy the other five, and how long a rate lasted would have to be worked out.
