# CLAUDE.md

## What this app is

Internal staff app for Studio Santé Active, a fitness and health studio, in production. Employees log training sessions (« séances ») and consultations against client services mirrored from the **Fliip** gym-management API; admins confirm them for payroll, adjust service usage and run the timesheet. UI copy and validation messages are in French.

## Read before working on

- **Writing or reviewing code**: `CODING_STANDARDS.md`
- **The Fliip sync, or anything that reads Fliip data or calls its API**: `docs/agents/fliip-sync.md`
- **Background jobs, anything slow or memory-heavy, deploys or seeds**: `docs/agents/deploy.md`
- **Views, stylesheets or Stimulus controllers**: `docs/ui.md`

## Commands

- After `bin/importmap pin`, check that no file name has a `#` and no file has relative imports (both break silently), then check it in a browser.

## Agent skills

- **Issue tracker**: Linear (team Informatique). Read `docs/agents/issue-tracker.md` before creating or changing anything in it.
- **Triage labels**: the five defaults, as the optional "Triage" label group. See `docs/agents/triage-labels.md`.
- **Domain docs**: single-context (`GLOSSARY.md`, `docs/adr/`). See `docs/agents/domain.md`.
