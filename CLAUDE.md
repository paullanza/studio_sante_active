# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Internal staff app for Studio Santé Active, a fitness/health studio. Employees log training sessions ("séances") and consultations against client services that are mirrored from the **Fliip** gym-management API. Admins confirm sessions and consultations for payroll and adjust service usage. UI copy and validation messages are in **French**. App time zone is `Eastern Time (US & Canada)`.

Stack: Rails 8.1, Ruby 3.4.13, PostgreSQL (needs the `unaccent` extension), Devise, Pundit, Hotwire (Turbo + Stimulus via importmap, so there is no Node build step), Sass compiled by `dartsass-rails` and served by Propshaft, pg_search, Pagy, Solid Queue (running inside Puma) with Mission Control at `/jobs`. Deployed on Render with its native Ruby runtime, configured in the Render dashboard (there is no `render.yaml`): `bin/render-build.sh` runs migrations and seeds on every build. There is no separate worker or cron service.

Solo lead dev (Paul) owns all architecture and maintenance decisions. The app is in production, so production safety matters. Work happens in bursts after long quiet periods, so a snapshot of the code may be stale: read the current file before changing it.

---

## Working agreement

- When a request is ambiguous in a way that would change the design or data model, ask before building; otherwise state your assumption and proceed. When several approaches are valid, give options with tradeoffs instead of one answer.
- Explain the why behind a recommendation, briefly. Keep messages concise; if more is needed, Paul will ask.
- Flag anything that adds a dependency, adds significant complexity, or needs a large refactor before doing it.
- Prefer simple, maintainable solutions over clever ones.
- Don't batch untested changes.
- Plan larger work in phases and list the files created or modified in each phase.
- Read the actual current file before changing it. Never assume a library is available; check the Gemfile.
- Verify the shape of data coming from the Fliip API or any external source. Never assume it.
- When diagnosing an error, read the server log or backtrace before proposing a fix: local logs and test output yourself, and ask Paul only for production logs you can't reach. Don't guess from a bare error message or failing test line. Confirm whether the problem is in production or local first.
- If something being done could cause a problem down the line, say so.

---

## Commands

```bash
bin/setup                       # install gems, prepare DB
bin/dev                         # dev server + Sass watcher (Procfile.dev); plain `bin/rails server` won't recompile CSS
bin/rails dartsass:build        # compile app/assets/stylesheets → app/assets/builds (gitignored; assets:precompile does this too)
bin/rails db:migrate
bundle exec rspec                                   # all specs
bundle exec rspec spec/models/session_spec.rb:12    # one example by line
bundle exec rubocop                                 # lint (rubocop-rails-omakase)
bundle exec brakeman -q                             # security scan
bundle exec bundle-audit check --update             # known-vulnerable gems
bin/rails fliip:sync            # full Fliip → local DB sync (lib/tasks/fliip_sync.rake)
```

`FLIIP_API_KEY` must be set (loaded from `.env` via dotenv-rails). `FliipApi::Client` calls `ENV.fetch` on it and raises if it is missing.

Prefer Ruby scripts over bash for API experiments. Save their output files next to the script, not in `/tmp`, so they show up in VSCode.

---

## Architecture

### Two kinds of "users"
- `User`: staff accounts (Devise). `role` enum: `employee`, `manager`, `admin`, `super_admin`. Sign-up requires a valid `SignupCode` (8 characters, expiring, consumed on create). An `active` flag blocks login, and `ApplicationController#logout_if_inactive` signs out deactivated users on every request.
- `FliipUser`: read-only mirrors of Fliip records, keyed by `remote_id` (Fliip's id). They have many `FliipContract`s and `FliipService`s. Don't edit Fliip-owned fields locally, because the next sync overwrites them.
  - Clients and Fliip staff both live here. Staff carry a `user_role` other than `"user"`; use `staff?` (`user_role.present? && user_role != "user"`). There is no separate column for this.

### Naming collision: `Session`
`Session` is a domain model (a booked training session), not an HTTP session. `SessionsController` / `resources :sessions` are this model's CRUD and are separate from Devise's `devise/sessions` login controller. The booking form lives at `seances/new` (`BookingsController#new`).

### Fliip sync (`app/services/fliip_api/`)
- `docs/fliip_api/` documents the Fliip API: the endpoints the app calls, its quirks, the full field reference and example responses. Check response shapes there before changing the sync.
- `Client` is the only HTTP layer: timeouts, retries, paging. It raises `FliipApi::NotFound` (400, unknown user) or `FliipApi::Unavailable`, and never returns `[]` on failure. Treat `Unavailable` as "unknown", never as "no data".
- `Mapper` turns API rows into the current columns. `UserSyncer` brings one user up to date (user, services, contracts), fetching everything before writing. It flags records Fliip stopped returning (`missing_from_fliip_at`, never deleted) and creates missing 0/0 `ServiceDefinition`s.
- Entry points (decisions in `docs/adr/0001-fliip-sync-jobs.md`): `UserSyncer#call_by_remote_id` (the client page's refresh, inline), `NewClients` (the booking page's "refresh clients", inline), `FliipRecentSyncJob` (hourly) and `FliipFullSyncJob` (nightly, and the « Synchronisation Fliip » page's button, `SyncsController`). The jobs are scheduled in `config/recurring.yml`, share one concurrency key, and raise at the end when a user failed, so failures show in Mission Control and on that page (`SyncStatus` reads Solid Queue's tables).
- A flagged service, or one whose client is flagged, can't be booked.

### Session quota math (core business logic)
- `ServiceDefinition` is keyed by Fliip's `service_id` (non-standard PK/FK on both sides). It holds the `paid_sessions` / `free_sessions` allowance for a service type. Admins set these. New definitions are created with 0/0.
- `FliipService` computes usage. Each `ServiceUsageAdjustment` holds one change: a `kind` (`paid_used`, `free_used`, `paid_bonus`, `free_bonus`) and an `amount` (ADR 0002). Allowed = definition + the `*_bonus` adjustments. Used = sum of session `duration` + the `*_used` adjustments. Remaining is clamped at 0. Values are floats because durations can be fractional.
- `Session` callbacks and validations on create: `session_type` is chosen automatically. It is `free` (an "absence") when the client was not present and enough free allowance remains, and `paid` otherwise. Quotas are enforced, cancelled services are rejected, the service must belong to the chosen client, and there is a ±30-day window around the service start/expiry dates.
- `Session` and `Consultation` both have a `confirmed` flag. `.confirm(ids, by:)` bulk-confirms them for payroll and records `confirmed_by`. Confirmations work by pay period (`PayPeriod`, two weeks from Sunday). `modifiable_by?` lets admins edit anything, while other users can edit only their own unconfirmed records.
- A séance on a semi-privé service (`FliipService#semi_prive?`, from the allocation's pay category) is created only inside a `SemiPriveGroup` of 2 to 4 clients sharing trainer, time, duration and presence, saved all or nothing; each séance still picks its own outcome. Older semi-privé séances have no group.
- A consultation links to at most one `FliipService`, and a service can have several consultations, within −14 days to +30 days of the consultation (by purchase date, else start date).

### Authorization
Pundit handles authorization, with one policy per model or area in `app/policies/` (headless ones like `:admin`, `:manager` and `:booking` cover pages with no single record). `ApplicationController` runs `verify_authorized` after every non-Devise action, so every action must call `authorize` (or `policy_scope`) or explicitly call `skip_authorization`. `Pundit::NotAuthorizedError` is rescued into a redirect with a French alert (`head :forbidden` for JSON). Some controllers override `user_not_authorized` to keep a page-specific redirect.

- Role checks go in policies, using the `ApplicationPolicy::RoleHelpers` predicates (`manager_or_above?`, `admin_or_above?`, ...). `admin?` and `super_admin?` are deliberately separate. Don't add `before_action` role guards or inline role checks in controllers or views; ask the policy (`policy(record).update?`).
- Record lists that depend on the role go through a policy `Scope`.
- After login, `ApplicationController#after_sign_in_path_for` and `RootController#redirect` route users by role: admins go to `/admin/dashboard`, managers to `/manager/dashboard`, and employees to their profile.

### Filtering and search
- Admin list filters go through each model's `apply_filters(params)`, which chains scopes. Search uses accent-insensitive `pg_search_scope`s.

### Frontend
`docs/ui.md` is the reference for every page: the layout, the tokens (dark and light, from the device setting or the « Plus » menu switch), the components and the forms. There is one layout, `layouts/application`, with the top nav in `layouts/_nav` and the flash in `shared/_flash`; controllers don't declare one. Forms use `StudioFormBuilder` (no simple_form, no Bootstrap). UI copy is French; the default locale is `:fr`, with English as a fallback for Rails keys `fr.yml` doesn't cover.

Pages are server-rendered partials with Turbo Frames and Streams, plus Stimulus controllers in `app/javascript/controllers/`. A record edited in place sits in its own frame (`dom_id(record)`): « Modifier » loads the edit card into it, the member `row` route (`GET /sessions/:id/row`) gives the card back on « Annuler », and `update`/`destroy` answer with Turbo Streams that replace the card and refresh the counts around it. JS packages are vendored into `vendor/javascript` and pinned in `config/importmap.rb` (`./bin/importmap pin <pkg>` downloads them; there are no CDN pins). Address autocomplete is the `<mapbox-search-box>` web component from `@mapbox/search-js-web`, created by `address_autocomplete_controller.js`; it writes the chosen address into the hidden `address` input. Clean up event listeners in `disconnect()` for Turbo compatibility.

Styles: Sass partials live in `app/assets/stylesheets/application/` and each must be listed with `@use` in `application.scss`. `dartsass-rails` compiles it into `app/assets/builds/` (gitignored) and Propshaft serves it; the raw `.scss` files are excluded from publishing in `config/initializers/assets.rb`. The Turbo and Stimulus pins resolve from gem assets, not from `vendor/javascript`.

---

## Known gotchas

- **Nil-guard pattern.** Never write `@ivar = value if condition` with no `else` in a controller. It leaves the variable `nil` on non-happy paths and crashes the view. The reference implementations are `SessionsController#load_staff` and `ConsultationsController#load_staff`, which use a ternary that defaults to `[]`. When touching a controller, check for this pattern.
- **Fliip API limit cap.** Very high `limit` values return `400 Bad Request` with an empty body. Use paginated requests (`limit=100` plus `offset`).
- **Silent logger crashes.** Non-UTF-8 characters in API responses once crashed the Rails logger silently and masked the real error. If logs go missing, suspect encoding before suspecting the logger config.
- **Render resources.** The web instance is small, and background jobs share it: Solid Queue runs inside Puma in async mode (threads, not forked processes). Keep heavy work (full syncs, large exports) in background jobs, never in web requests, and treat memory use as a design constraint.
- **Build side effects.** `bin/render-build.sh` runs migrations and seeds on every deploy, so seeds must be idempotent.
- **Vendored importmap pins can be silently broken.** `bin/importmap pin` downloads one file per package. It breaks if a file name contains `#` (Rails drops the pin and logs "Importmap skipped missing path") or if a file has relative imports like `from"./x.js"` (the sibling files aren't downloaded). Check both after pinning, and confirm in a real browser: specs can't catch it.

---

## Planned direction

Work is sequenced in phases. Bugs and stability come first, so don't start a later phase early without checking with Paul:

1. Codebase audit and stabilization: section by section, from the Fliip sync up to the dashboards. The front-end rebuild (dark and light, mobile-first, no Bootstrap) is done.
2. Timesheet
3. Analytics and client map

---

## Code conventions

- Use `bin/rails generate` for new models, controllers, and services so migration, model, factory and spec are wired together. Don't hand-write these files from scratch.
- Keep UI copy and validation messages in French.
- Retired enum values get a commented-out line reserving the ordinal instead of silent deletion.
- JavaScript/Stimulus is out of scope for automated tests.

---

## Testing

RSpec, FactoryBot (`spec/factories/`), Shoulda Matchers and Faker, with config in `spec/support/`. Request specs sign in with Devise's `sign_in`. `spec/factories_spec.rb` lints every factory and trait. Bullet is enabled in development only. CI (`.github/workflows/ci.yml`) runs Brakeman, bundler-audit, `bin/importmap audit`, RuboCop and RSpec on every pull request, plus a production boot check (production gems only, assets compiled twice, then booted); specs run on Postgres 16 like production, and the dependency audits also run weekly; the existing RuboCop offenses are listed in `.rubocop_todo.yml`, so new code must be clean.

- The Fliip API is never called in specs, and WebMock blocks all outside network calls. `Client` specs stub HTTP with WebMock; everything above it stubs `FliipApi::Client` (or `FliipApi::UserSyncer`) with an `instance_double` (see `spec/services/fliip_api/user_syncer_spec.rb`).
- Policy specs live in `spec/policies/` and use pundit-matchers, with `user_for(role)` (from `spec/support/roles.rb`) to build one user per role. `spec/requests/role_access_spec.rb` is the route-by-role matrix: update it when a route or its access changes.
- Every new file or class gets specs in the same pass. Controller changes ship with their request specs, and policy changes with their policy specs.
- When adding to an existing spec file, add only the new block. Don't rewrite the whole file.
- Request specs shouldn't match on `response.body` unless there is no other way. Prefer flat `context` structures over deeply nested ones.
- `after_commit` callbacks don't fire in RSpec (transactions wrap specs and never truly commit). Test the private method directly via `send` instead.

---

## Schema changes

When a table is modified (field added, removed, or changed), check and update all of these in the same phase, without being asked:

- Factories
- Views and forms that render the changed fields
- Service objects that touch the table, including the Fliip sync
- Controllers, especially strong params
- Colspan values on empty-state rows and any other multi-column-spanning rows

Don't add editable local fields on top of Fliip-owned columns. Data migrations use local `Migration*` model classes scoped to the migration file, never live application models. Flag any migration that locks a large table or can't be rolled back before running it.

---

## Refactor safety

- Never blind find-and-replace a method call across the app. First check whether the same value is used as a comparison or lookup key (case statements, `where` clauses, enum matching). Those keep their exact original value; only true display usages change.
- Never suggest or start a change that needs significant refactoring without flagging the scope first.

---

## Linear

Work is tracked in Linear.

- Issue creation requires the team to be set (it can fail silently without it).
- Status must reflect reality. When an issue's original scope is complete, close it immediately and open a new issue for follow-on work.
- Prefer one issue over several for small, tightly-related changes. Capture follow-up items as new issues.
- Issue descriptions are first person, concise but detailed, scoped as a single branch of work. Describe only what is done or what is left.
- `save_issue` with `parentId: None` clears parent/child links. `blockedBy` takes an array of issue IDs. State names work as literal strings. Project updates need the project ID, not the name.
- `save_project` 502 timeouts often succeed server-side. Verify with `get_project` before retrying.

---

## Agent skills

### Issue tracker

Issues live in Linear (team Informatique), accessed through the Linear MCP tools. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default triage labels, as the optional single-select "Triage" label group in Linear. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
