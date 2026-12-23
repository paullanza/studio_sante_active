# 4. Timesheet hours are computed until transmitted, then frozen

Status: accepted (2026-12-07)

A timesheet's séance and consultation hours (computed hours) are worked out from the séances as they stand, not typed in, because trainers forget to log séances and admins fix them while confirming for payroll. That only holds until pay is sent. When a timesheet becomes Transmise (an admin sets it, or it happens on its own at 16:00 on the Tuesday after the period), the app saves its hours per day and pay category. From then on, a séance or consultation in that period that is logged, edited or deleted late changes nothing there: the app compares the saved figures with the séances and puts the difference on the staff member's current timesheet as an automatic hours correction. Missing hours are always paid on the next timesheet, never by rewriting a period that was already paid, and changing an allocation's pay category later can't re-sort paid hours either.

The one exception is a super admin changing a Transmise timesheet directly, for when the transmitted figures themselves were wrong. Each such change needs a reason, is logged, and is shown prominently at the top of that timesheet. It creates no correction.

Someone who has left has no next timesheet (amended 2026-12-22, see ADR 0006). Until their last timesheet is Transmise, corrections from earlier periods go on that one. After that, a late change to one of their séances creates no correction: their final pay is settled.

Séances dated before 20 December 2026, the first period kept in the app, never create corrections: those periods were paid from the spreadsheet.

## Considered options

- **Always compute live, never save.** Simplest, but any later edit to a séance or an allocation would silently change what a paid period shows, and nothing would tell the admin that hours were owed.
- **Block logging séances in a transmitted period.** Keeps paid periods intact, but the client's service counts would drift, which is what the séance rules exist to prevent.
- **Corrections entered by hand for late séances.** Works only if someone notices, and noticing is the step trainers already forget.
