# Issue tracker: Linear

Issues and specs for this repo live in Linear, team **Informatique** (key `ENG`). Use the Linear MCP tools for all operations. If the tools are not connected, stop and ask Paul to reconnect them; don't work from memory or truncated descriptions.

## How the work is organised

- **Project**: one per body of work (e.g. "Timesheet", P-ENG-12). Its description is the project's spec, ending with its "Done when": the source of truth for the project's rules and plan. Read it before starting any issue in the project.
- **Milestones**: the project's phases, named with a number (`0. Front-end foundation`, `1. Fliip sync`, ...). Every issue in a project with milestones belongs to one.
- **Issues**: one branch-sized unit of work each. Parent/sub-issue links are not used; ordering comes from `blockedBy` / `blocks`, and `relatedTo` links issues that touch the same area.
- **Project statuses** (French in this workspace): En réserve (idea), À faire (planned), En cours (started), Terminé (done).

## Issue statuses

- **Backlog**: an idea or follow-up, not yet scheduled.
- **Planning**: scoped into a milestone, not started. The default for issues created from a spec.
- **In Progress**: being worked on now.
- **Blocked**: started but waiting on something outside the issue.
- **Done** / **Canceled** / **Duplicate**: closed.

Status must reflect reality. Leftover work stays in the current issue or project.

## Conventions

- **Create an issue**: `CreateIssue` with `team: "Informatique"`, `assignee: "me"`, a `project`, its `milestone`, a status (usually Planning), and one label from each required group: Domaine, Enjeu, Type, Énergie, Taille. The Triage group is optional (see `triage-labels.md`). Never use the retired groups (Area, Ancien Type). After creating it, say which labels you picked.
- **Before creating one**: search the existing issues for a duplicate, above all in the "Codebase Audit & Stabilization" project. If one already covers it, comment there instead. A bug found while working on something else is noted on the relevant audit issue, not fixed on the spot.
- **Titles**: plain English, sentence case, saying what changes (`Fix the FliipService usage N+1`, `Journey map: home base by role`).
- **Descriptions**: first person, concise but detailed, scoped as one branch of work. Describe only what is done or what is left. The usual shape:
  - an opening line linking it to the spec: `Part of <Project name> (see the project description).`
  - `##` sections for the problem, the constraints and the approach
  - the closing sections in **Ticket format** below
- **Taille XL** means the issue must be split before it's built (a design issue may be XL on purpose until the design settles).
- **Read an issue**: `RetrieveEntities`, with its description and relations selected. Read it in full before starting work.
- **Find issues**: `SearchEntities`, or `ListIssues` filtered by team, project, milestone, label or state.
- **Blocking**: `blockedBy` / `blocks` take arrays of issue IDs. `relatedTo` for loose links.
- **Comment**: `PostComment`.
- **Labels**: groups are single-select, so a new label from a group replaces the old one.

## Ticket format

A ticket ready for a build ends with two sections:

- **Acceptance criteria**: each one a behaviour a spec can check, said as what someone sees or can do ("a member with an unpaid invoice sees the hold banner"), not a task ("add a banner partial"). These are the agreed seams for `tdd`: the build writes their specs first, without asking.
- **Check by eye**: what Paul looks at once it's built: the URL or nav link, the dev account to sign in as, and the data that should be on screen.

## When a skill says "publish a spec" (`/to-spec`)

Write it as the relevant project's description (`UpdateProject`), ending with the project's "Done when", not as an issue or a separate document. If the work has no project yet, propose one (name, summary, milestones) and confirm with Paul before creating it. The `ready-for-agent` label belongs on the issues that `/to-tickets` creates, not on the project.

## When a skill says "publish to the issue tracker" (`/to-tickets` and others)

Create Linear issues following **Create an issue** above, in dependency order so blockers exist first, and wire `blockedBy` with the native relation rather than text in the body. Put each issue in the right milestone. Confirm the list with Paul before creating them.

## When a skill says "fetch the relevant ticket"

`RetrieveEntities` with the `ENG-xx` identifier.

## How work gets closed

Work closes through git, and Paul merges.

- **Branch**: one per issue.
- **Commits**: one per issue. Imperative subject, a prose body explaining what and why, then a line with the `ENG-xx` identifier.
- **PR**: one per issue, opened when it's ready for review. The body has a Summary, a "Things worth a look" or Behaviour changes section where useful, a Merge note asking for **Create a merge commit** or **Rebase and merge** (never Squash), a `Closes ENG-xx` line, and a Testing section.
- **Never merge.** Merging doesn't move issues to Done in this workspace, so after Paul merges, clean-up checks the PR is merged and sets the issue to Done by hand.

## Pull requests as a triage surface

**PRs as a request surface: no.**

## Wayfinding operations

Used by `/wayfinder`. _Not yet used in this repo; confirm the shape with Paul the first time._

- **Map**: an issue whose title starts with `Map:`, in the relevant project and milestone, holding the Notes / Decisions-so-far / Fog body. Its outputs (design notes, decisions) go into the project's description, the spec.
- **Child ticket**: an issue in the same project and milestone, with Type `Décision`, linked to the map with `relatedTo` and listed in the map body.
- **Blocking**: `blockedBy` on the child. A ticket is unblocked when every blocker is Done or Canceled.
- **Frontier query**: the map's open tickets, minus any with an open blocker or an assignee other than the driver. The first in map order wins.
- **Claim**: set state In Progress, as the session's first write.
- **Resolve**: `PostComment` with the answer, set state Done, then add a pointer (gist + link) to the map's Decisions-so-far.
