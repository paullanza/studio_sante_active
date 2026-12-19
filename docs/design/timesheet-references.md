# Timesheet design references

Outside timesheet designs (monday.com and My Hours) to look at for the timesheet redesign. They are inspiration only: build from `docs/ui.md` and the mockups in this folder, and never copy a design or its assets outright.

Researched December 2026 from the vendors' help centres and product pages. Where the first-party docs are silent, this says so instead of guessing. support.monday.com refuses automated fetches, so the monday points come from its help-centre article text as indexed by search; check them against the live pages before relying on a detail.

---

## monday.com

monday has **no native timesheet screen**. Time is a column on an ordinary board, and "timesheets" are boards built from templates. Submit/approve/lock flows come from marketplace apps (marked *third-party* below). Several independent guides say the same: native tracking has no submit, approve or lock step ([Timely, third-party][timely]; [Avisi guide, third-party][avisi-guide]).

### The grid
- A board is a table: **rows = items** (in a timesheet board, one entry or task), **columns = typed fields** (status, people, date, numbers, time tracking, formula). Rows sit in **groups** (coloured, collapsible sections), e.g. one group per week ([Numbers column][m-numbers]; [timesheet template blog][m-tpl]).
- There are no day columns. Days are a Date column on each item, or one group per week.
- **Column totals** sit in a footer at the bottom of each group ("Show column summary" in the column settings); a Numbers column sums per group, so "Week 1" and "Week 2" each get their own total ([Numbers column][m-numbers]).
- The Time Tracking column doesn't total across items by itself; the help centre says to add a Formula column or a widget ([Time Tracking column][m-tt]). Row totals are a Formula column ([Formula column][m-formula]).

### Per-day detail and notes
- **Click a Time Tracking cell -> a popover log** of that item's timer sessions, each editable; "Add session manually" adds a past range (no future times) ([Time Tracking column][m-tt]).
- Notes don't live in the grid. Each item opens a **side panel (Updates section)**: a conversation thread, plus tabs such as the Item Card (chosen columns) and the Activity Log ([Item Card][m-card]; [Activity Log][m-log]). Long text sits in the item's Item Description ([Item Description][m-desc]).
- So a note attaches to the **item (row)**, never to a cell or a day.

### Entries for a day
- Each session in the log has a start, an end, a duration, and who started and stopped it; the API also flags which parts were **entered manually** (`manually_entered_start_date` and so on) ([API reference][m-api]).
- No per-day list view: you filter or group the board by date ([Group by][m-group]).

### Approvals and status
- Native: a **Status column** (coloured pill labels, up to 40, grey default) used as "Submitted / Approved", plus automations such as "move to the Approved group" ([Status column][m-status]; [template blog][m-tpl]).
- *Third-party* (Tracket): statuses submitted, approved, rejected, reopened, locked; a **status bar** at the top of the timesheet shows timesheet status, worked hours vs capacity, and billable hours; Team > Approvals lists every timesheet with its approver and a "View" link ([Tracket approvals, third-party][tracket]).

### Corrections to past periods
- Editing a logged session **turns the edited value red**; hovering a session shows an X to delete it; every timer change goes to the item's Activity Log ([Time Tracking column][m-tt]).
- No notion of a correction paid in a later period.

### Rates and categories
- No rate model. Rates are a Numbers column you add yourself ("add columns for dates, projects, rates, and approvals") ([template blog][m-tpl]).
- Categories are a Status or Tags column; the footer can summarise them per group ([Status column][m-status]; [Numbers column][m-numbers]).

### Manager view
- A **Time Tracking widget** on a dashboard sums Time Tracking columns across one or more boards ([widget][m-widget]); the Workload view shows load per person ([Workload][m-workload]).
- "Group by" any column (e.g. person) gives one section per employee with its footer totals ([Group by][m-group]).

### Density, colour, mobile
- Dense, spreadsheet-like rows. **Colour carries meaning**: group colour stripes, solid status pills. The board is the screen; detail goes to the side panel.
- Mobile: the app has a My Work list of your items ([Mobile My Work][m-mobile]); not researched further.

---

## My Hours

A purpose-built time tracker. One timesheet per user per **timesheet period**, set account-wide: weekly, bi-weekly (from a chosen date), semi-monthly or monthly ([Timesheet period][h-period]).

### The grid (Track page, Timesheet view)
- **Rows = Project/Task, columns = the days of the period**; a monthly period shows the whole month ([Track time][h-track]; [Timesheet period][h-period]).
- Adding a second row with the same Project/Task makes a **sub-row** under it for another time slot ([Track time][h-track]).
- **Row totals** at the end of each row, with a trash icon that deletes all that row's entries ([Start tracking][h-start]).
- Day (column) totals and the period total: not described in the help centre. The free spreadsheet templates advertise daily and weekly totals ([templates][h-templates]); treat the app's footer row as unverified.
- **Non-working days are greyed** and can be hidden with an eye icon; time on them still counts ([Timesheet period][h-period]).
- Spreadsheet-style keyboard entry: arrow keys between rows, Tab across the period ([How it works][h-how]).
- Timer: a Play icon at the end of a row runs in today's cell ([Track time][h-track]).
- "Copy previous period": rows only, or rows with logs ([Track time][h-track]).

### Per-day detail and notes
- A grid cell shows hours only. **Open the entry** (on mobile, tap it) to add the description/notes, tags, attachments and the non-billable flag ([Mobile: track time][h-mobile]).
- Notes attach to the **time log**, not to the day or the cell ([Track time][h-track]).

### Entries for a day (Day view)
- One day at a time, as a **chronological list of logs** plus a **visual timeline** to spot gaps ([Start tracking][h-start]).
- Each log: project, task, description, start/end or duration, tags, expenses, attachments ([Start tracking][h-start]).
- **Grouping** merges identical logs into one line; ungrouped they list in time order ([Start tracking][h-start]).
- Logs with no project don't show in the Timesheet view, only in the Day view, which blocks submission ([Can't submit][h-submit]).

### Approvals, submission, locking
- Manual mode puts a **Submit** button top-right of the weekly Track view; without it, logs submit automatically ([Mobile: track time][h-mobile]). Submitting sends the whole period, checked against target hours ([Timesheet period][h-period]).
- After submission: "pending for approval", the supervisor is emailed, then **approve or reject with an optional note**; the employee gets the note by email, fixes and resubmits ([Approval process][h-approval]).
- Statuses per log: **Approved, Rejected, Pending, Unsupervised** (no approval required) ([Approve individual logs][h-approve-log]).
- Approval locks the approved entries for the user, but they can still add new time and resubmit. Separate **period locking** (daily, weekly, monthly, or N days after the period ends) blocks users and managers; **admins can still edit locked periods**, and can unlock a period for one user ([Timesheet locking][h-lock6]; [Lock the date period][h-lock]).

### Corrections to past periods
- No "correction" object. Admins edit locked or approved logs in place; every change is in the **Audit log** report ([Lock the date period][h-lock]; [Approval process][h-approval]).
- Admins can **switch to another user's timesheet** to view or edit it ([Start tracking][h-start]).
- Rate changes never rewrite locked, invoiced or approved logs ([Hourly rates][h-rates]).

### Rates, billable, categories
- **One default labour rate and one default billable rate per user**, overridable per project; rate changes can apply from a chosen date ([Hourly rates][h-rates]).
- Billing can be user-, task- or project-based; projects or tasks can be non-billable, and a single log can be flagged non-billable ([T&M billing page][h-billing]; [Mobile: track time][h-mobile]).
- Categories are projects, tasks and tags: they become **rows**, never extra columns.

### Manager view
- **Approvals tab**: date range and user filters; one row per member with their pending logs; select several members, then **Approve Pending / Reject Pending**; click a member for View & Manage logs, Contact, Approval reviews (status history), Approved (reject what was approved); sortable columns, an optional Activity chart, Excel export ([Approve in bulk][h-bulk]).
- **Detailed view**: every log as a configurable table, grouped and summed by day, client, user and so on; detail level from "group totals only" to "logs with notes"; inline and bulk edit; thumbs up/down per log once the "Approval status" column is added ([Detailed report][h-detailed]; [Approve individual logs][h-approve-log]).
- **Timesheet report**: per member, total hours for the period and how they split across clients, projects and tasks ([Reports][h-reports]).
- Emails: weekly team summary, and a list of who hasn't submitted the day after the period ends ([How it works][h-how]; [Approval process][h-approval]).

### Density, colour, mobile
- Docs don't describe colour; the visible conventions are greyed non-working days and icon actions (play, trash, thumbs).
- Mobile: a Daily view (timer and log list, swipe between days) and a Weekly view (add a row, type hours per day, open an entry for notes); a Submit button top-right ([Mobile: track time][h-mobile]).

---

## Where both assume one rate per person

- My Hours: a person has **one labour rate** (per project at most), and categories are **rows** (project/task), so a person's period is "N rows x 14 days", all priced the same.
- monday: no rates at all; one number per item.
- We have the opposite shape: **one row per day, ~10 hour columns across 6 pay categories**, each paid differently, six of them computed from sessions. So:
  - Keep categories as **columns** (our grid's transpose of My Hours), with a footer of **column totals** per pay category, which is what payroll reads.
  - Group the columns under their 6 category headers (Prés/Abs/Doss sub-columns), like monday's grouped column header.
  - Mark computed columns (from sessions) visibly differently from typed ones.

## Patterns worth stealing

1. **Cell = number, detail on click** (both). A day's sessions and its note open in a popover or drawer from the date, so the grid stays one dense line per day and the notes column goes away.
2. **Status bar above the grid** (Tracket on monday): Ouverte/Fermée/Vérifiée/Transmise pill, period total, and per-category totals in one strip.
3. **Footer totals per column, per group** (monday): one footer per week (Semaine 1, Semaine 2) plus a period total, so the two weeks read like monday's two groups.
4. **Greyed non-working days, hideable** (My Hours): Sundays or days off fade, with a toggle to hide empty days.
5. **Day view as a compact list or timeline** (My Hours): in the drawer, sessions as one line each (time, client, service, Prés/Abs, duration), grouped when identical.
6. **Edited values marked** (monday turns edits red): a cell with a correction gets a small marker; hover or click shows "+1,5 h, worked 12 Nov, reason, by whom".
7. **Corrections as their own list, not edits in place**: both tools edit locked periods in place and rely on an audit log. Our signed corrections paid on the current period are better shown as a separate "Corrections" block under the grid, with their own row in the totals footer, so the original figures stay visible.
8. **Manager page = one row per employee, bulk actions** (My Hours Approvals): name, Week 1 / Week 2 / total hours, per-category totals, status pill, corrections count; select several, then "Vérifier" / "Transmettre"; click a row to open that timesheet. Filters by status and by "not yet closed".
9. **Reject/reopen with a note** (My Hours): sending a period back to Ouverte carries a short message the employee sees on the timesheet.
10. **Admin can open anyone's timesheet in the same screen** (My Hours "switch user"): the manager page links to the employee's own grid rather than a separate admin layout.
11. **Mobile**: My Hours splits Daily (list) and Weekly (grid). For us: on mobile, one card per day (date, total, category chips), tap for the session list and note; the wide grid only on desktop.

---

[m-tt]: https://support.monday.com/hc/en-us/articles/360001143809-The-Time-Tracking-Column
[m-widget]: https://support.monday.com/hc/en-us/articles/360013805639-The-Time-Tracking-Widget
[m-api]: https://developer.monday.com/api-reference/reference/time-tracking
[m-numbers]: https://support.monday.com/hc/en-us/articles/115005310565-The-Numbers-Column
[m-formula]: https://support.monday.com/hc/en-us/articles/360001235445-The-Formula-Column
[m-group]: https://support.monday.com/hc/en-us/articles/4452237638546-Group-your-board-by-anything
[m-card]: https://support.monday.com/hc/en-us/articles/360017143959-The-Item-Card
[m-log]: https://support.monday.com/hc/en-us/articles/115005310745-The-Activity-Log
[m-desc]: https://support.monday.com/hc/en-us/articles/17653444316562-The-Item-Description
[m-status]: https://support.monday.com/hc/en-us/articles/360001269685-The-Status-Column
[m-workload]: https://support.monday.com/hc/en-us/articles/360010166559-Resource-management-with-Workload
[m-mobile]: https://support.monday.com/hc/en-us/articles/360019159959-Mobile-app-My-Work
[m-tpl]: https://monday.com/blog/task-management/time-sheet-template/
[tracket]: https://docs.apps.avisi.com/tracket/features/approvals/introduction
[timely]: https://www.timely.com/blog/monday-time-tracking/
[avisi-guide]: https://apps.avisi.com/post/monday-com-time-tracking-guide
[h-track]: https://help.myhours.com/en/articles/4698863-2-3-track-time
[h-start]: https://help.myhours.com/en/articles/2215696-2-4-start-tracking
[h-period]: https://help.myhours.com/en/articles/17225572-timesheet-period
[h-submit]: https://help.myhours.com/en/articles/10250059-i-cannot-submit-my-timesheet
[h-mobile]: https://help.myhours.com/en/articles/9014955-mobile-app-track-time
[h-approval]: https://myhours.com/timesheet-approval-process
[h-approve-log]: https://help.myhours.com/en/articles/6912112-4-timesheet-approval
[h-bulk]: https://help.myhours.com/en/articles/9009290-4-approve-logs-in-bulk
[h-lock6]: https://help.myhours.com/en/articles/6912131-6-timesheet-locking
[h-lock]: https://help.myhours.com/en/articles/4190862-lock-the-date-period-for-editing
[h-rates]: https://help.myhours.com/en/articles/2720790-update-team-member-s-hourly-rates
[h-billing]: https://myhours.com/time-and-materials-billing-software
[h-detailed]: https://help.myhours.com/en/articles/4699656-detailed-report
[h-reports]: https://help.myhours.com/en/articles/2723957-3-4-get-your-reports
[h-how]: https://myhours.com/how-it-works
[h-templates]: https://myhours.com/free-timesheet-templates-excel-word-sheets
