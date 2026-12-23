# Studio Santé Active

The staff app where trainers log séances and consultations against the services clients bought in Fliip, and admins confirm that work for payroll.

UI terms are French, code terms are English. Entries give both where they differ.

## People

**Staff member** (« membre du personnel », the group is « personnel »):
Someone who works or has worked at the studio. Their role (employee, manager, admin or super admin) decides what they can do while they have access to the app.
_Avoid_: User (on its own), « employé » (that's one role)

**Past staff** (« anciens »):
Staff members whose last employment period has ended. They keep their record, and lose access to the app once their last timesheet closes.
_Avoid_: Inactive staff, former employees

**Employee number** (« numéro d'employé »):
A staff member's number in the payroll system. It belongs to one person only, and they keep it if they come back.
_Avoid_: Employee ID, user ID

**Poste** (« poste »):
A staff member's job title, for example trainer or front desk. They hold one at a time, each from a start date. It says nothing about what they can do in the app: that's their role.
_Avoid_: Role, position, job

**Employment period** (« période d'emploi »):
The time from a staff member's first day worked to their last, open while they still work here. Someone who comes back starts a new one, with a new poste and new pay rates.
_Avoid_: Contract, active status

**Client** (« client »):
Anyone in Fliip who can hold services. Fliip staff who buy services are clients too, and they aren't separated from other clients.
_Avoid_: Member, customer, Fliip user (in the UI)

## Fliip data

**Service** (« service »):
A package a client bought in Fliip, with start and expiry dates. Séances are booked against it.
_Avoid_: Forfait, package, purchase

**Allocation** (`ServiceDefinition` in code):
The number of séances and absences allowed for one kind of service, and the pay category its séances count in. Admins set it by hand because Fliip doesn't provide it, and it doesn't change once set. Séances go by 0.5 (a 30 min séance counts as half); absences are whole numbers. Séances that aren't a whole number make it a 90-minute service (see Séance).
_Avoid_: Service definition, service type (in the UI)

**Abonnement** (`FliipContract` in code):
A client's gym membership in Fliip, giving access to the gym and group classes. The app only keeps it for reference: nothing is booked or counted against it.
_Avoid_: Contract (in the UI), subscription

**Removed from Fliip** (« Retiré de Fliip »):
A client or service that Fliip no longer returns. It is kept with its history but can't be booked.
_Avoid_: Deleted, archived

## Séances

**Séance** (`Session` in code):
One booked slot where a staff member trains a client, logged against one of the client's services. It lasts 1 h or 30 min, and a 30 min séance counts as half. On a **90-minute service** it lasts 1 h 30, and only that, and counts as 1.5: a service is a 90-minute one when its allocation's séances aren't a whole number (1690 is one 90-minute séance, 1.5).
_Avoid_: Session (in the UI), booking, appointment

**Semi-privé**:
A séance time shared by 2 to 4 different clients, each on one of their own semi-privé services. It counts as one séance for each client, and as one séance's time for the staff member. Every client's séance in it has the same staff member, time, duration and presence: if anyone came, all are logged present; only if all were absent are they all absent. Each client's séance still takes its own outcome from that client's service (Présent·e, Absence or -24h). A service whose allocation's pay category is Semi-privé is booked only this way, as one **semi-privé group** holding one séance per client, and the group is logged whole or not at all. Semi-privé séances logged before groups existed belong to no group.
_Avoid_: Group séance, duo

**Présent·e** (outcome):
A séance where the client was present. It uses one of the service's séances. The code calls this outcome `chargee`.
_Avoid_: Chargée, paid session (in the UI)

**Absence**:
A séance where the client was absent and the service still had an absence left. It uses an absence, not a séance. A service's absences go to its earliest missed séances by date, whatever order they were logged in. How it shows: `docs/ui.md` « Séance outcomes ».
_Avoid_: Free session, no-show

**-24h**:
A séance where the client was absent and the service had no absences left, so it uses a séance instead. Cancellations made more than 24 hours ahead are not logged. How it shows: `docs/ui.md` « Séance outcomes ».
_Avoid_: Late cancellation, charged absence

**Presence** (« présent » / « absent »):
Whether the client or prospect showed up. It is always logged, on séances and consultations alike.

**Overrun** (« dépassement », shown as « 12 mois + 17 j »):
The number of days a service's end date runs past its planned end: the start date plus the planned length in months, from Fliip's duration (« 12 Mois ») or, when Fliip says « Indéfini », from « N mois » in the service name. Up to 2 days past is how the calendar falls and isn't an overrun.
_Avoid_: Extension, overtime

**Behind pace** (« en retard »):
A service whose share of séances used trails the share of its time gone by 15 points or more. Its Séances bar turns yellow, then orange from 25 and red from 40. Never while the allocation is to define.
_Avoid_: Late, overdue

**Renewal** (« renouvellement »):
A service ending is renewed when the same client has another service that starts between 30 days before and 60 days after its end date, whoever works the new one. « Personnel » counts, for each staff member, their services ending in the month and how many are renewed.
_Avoid_: Re-purchase, rebuy

**Complete service** (« Toutes les séances utilisées »):
A service with no séances left. It can't be booked, even if it still has absences, because an absence can never stand in for a séance.
_Avoid_: Expired, finished (those are about dates)

**Adjustment** (« ajustement », `ServiceUsageAdjustment` in code):
A manual change to one service's counts: séances or absences granted beyond the allocation, or usage recorded without logging séances one by one.
_Avoid_: Hours correction, bonus, override

**Flag** (« signal »):
Why a service needs following up on the dashboard. A service can carry several (`ServiceWatch` in code):
- **Terminé, encore actif**: the end date has passed but Fliip still says the service is active.
- **Se termine bientôt**: it ends within 30 days.
- **En retard**: the share of séances used trails the share of time elapsed by 15 points or more, the progress bars' yellow.
- **Sans séance récente**: no séance by anyone for more than 14 days, counted from the start date while there is none yet.
- **Presque épuisé** / **Séances épuisées**: 2 séances or fewer left, or none left while the service is still active.
_Avoid_: Alert, warning, reason

## Consultations

**Prospect** (« prospect »):
Someone who isn't a client yet. Their details are typed into the consultation by hand, with a phone or an email to reach them.
_Avoid_: Lead, client (until they buy)

**Consultation**:
A meeting between a staff member and a prospect. It lasts 1 h or 30 min. The staff member is paid for it as a private-training séance, whether the prospect was present or absent. It never uses a service's séances or absences.
_Avoid_: Trial, evaluation

**Linked consultation**:
A consultation attached to the service the prospect bought afterwards. A consultation links to at most one service, and a service can have several consultations, for example when the prospect missed the first one.
_Avoid_: Converted consultation, associated consultation

**No purchase** (« Aucun achat »):
The follow-up outcome of a consultation that ended without a sale. Managers and above set it on a consultation without a service, whether or not a client is linked; only admins can undo it. Linking a service clears it.
_Avoid_: Lost, rejected, closed

## Payroll

**Signature sheet** (« feuille de signatures »):
The paper a client signs when present at a séance. It is the studio's proof of attendance if an employee or a client ever disputes one.

**Confirmed** (« confirmé »):
A séance or consultation an admin has checked against the signature sheet and approved for payroll. Only admins can change it once it's confirmed.
_Avoid_: Approved, validated, paid

**Pay period** (« période de paie »):
A two-week cycle, Sunday to Saturday inclusive, that staff are paid on.
_Avoid_: Pay cycle, week

**Timesheet** (« feuille de temps »):
The hours one staff member worked in one pay period, day by day. Séance and consultation hours come from what was logged; the other hours the staff member enters. Everyone employed during the period has one, whatever their role and even if they worked no hours, and past ones stay to be checked.
_Avoid_: Time card, hours sheet

**Timesheet status** (« statut »):
Where a timesheet is on its way to payroll:
- **Ouverte**: during the pay period and the Sunday after it. The staff member enters their hours.
- **Fermée**: from the Monday. Only admins change it now.
- **Vérifiée**: an admin has checked it against the confirmed séances.
- **Transmise**: pay has been sent, by an admin or on its own at 16:00 on the Tuesday after the period. Any later change to its hours goes on the current timesheet as an hours correction, unless the staff member's file is closed.
_Avoid_: Approved, submitted, locked, paid

**Closed file** (« fin d'emploi réglée »):
A staff member who has left and whose last timesheet is Transmise. A séance or consultation logged or changed after that no longer touches any timesheet.
_Avoid_: « Dossier fermé » (Dossiers are time spent on client files)

**Pay category** (« catégorie de paie »):
A kind of work paid at its own rate: Admin, CEG (group classes), Comptoir, Entraînement privé, Semi-privé and Services spéciaux. Entraînement privé covers private séances, consultations and Dossiers (time spent on client files). The allocation of a kind of service says which of the last three its séances count in.
_Avoid_: Rate, column, type

**Pay rate** (« taux »):
What a staff member is paid per hour in one pay category, from a start date until that category's next rate or their last day.

**Minimum wage** (« salaire minimum »):
Québec's legal hourly minimum, from a start date until the next increase. It is a staff member's Comptoir pay rate unless an admin has given them another.
_Avoid_: Minimum (on its own), base rate

**Computed hours** (« heures calculées »):
Timesheet hours that come from the séances and consultations logged. Nobody types them: until the timesheet is Transmise they follow the séances, and otherwise only an admin's hours correction changes them.
_Avoid_: Automatic hours, session hours

**Entered hours** (« heures saisies »):
Timesheet hours the staff member types in: Admin, CEG, Comptoir and Dossiers.
_Avoid_: Manual hours, other hours

**Hours correction** (« correction d'heures »):
Hours added to or taken off a timesheet to make up for a mistake in an earlier pay period, with a note saying why. It always goes on the current timesheet, or on the last one of someone who has left, never back on the earlier one.
_Avoid_: Adjustment (that's a service's counts), fix
