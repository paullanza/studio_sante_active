# Rebuilding a page (Total Restructure)

Rules for every issue in the Linear project Total Restructure. The issue's own Agent notes say what to build; this file says how. `CLAUDE.md` still applies in full.

## Before you start

- Read `CLAUDE.md`, `GLOSSARY.md`, `docs/ui.md` and the issue, including what blocks it. Don't start an issue whose blockers aren't merged.
- Use the terms in `GLOSSARY.md`, in code comments and in UI copy alike.
- Mockups live in `docs/design/` (inline-styled HTML). When an issue names one, match its structure, order and wording. When none exists, build from `docs/ui.md` components and the layout the issue describes.
- Work in your own worktree on a short branch named `paullanza/<issue-number>-<short-slug>` (e.g. `paullanza/190-rebuild-rules`), not Linear's long branch name: `git worktree add ../studio_sante_active-eng-NNN -b paullanza/NNN-<slug> origin/main`. That sets the branch's upstream to `origin/main`: run `git branch --unset-upstream`, and push later with `git push -u origin <branch>`.

### Worktree databases

Each worktree gets its own development and test databases before any `db:` task. `config/database.yml` hardcodes the names, but dotenv-rails loads per-environment files, so no code change is needed. All `.env*` files are gitignored.

1. `cp ../studio_sante_active/.env .env` (the Fliip and Mapbox keys).
2. `.env.development.local`: `DATABASE_URL=postgres:///studio_sante_active_engNNN_development`
3. `.env.test.local`: `DATABASE_URL=postgres:///studio_sante_active_engNNN_test`
4. Development database, as a copy of the main dev data: `createdb -T studio_sante_active_development studio_sante_active_engNNN_development`. It fails while anything is connected to the main dev database; then use `bin/rails db:prepare` instead.
5. Test database: `RAILS_ENV=test bin/rails db:prepare`
6. Check which database each environment hits before running anything: `bin/rails runner 'puts ActiveRecord::Base.connection_db_config.database'`, and again with `RAILS_ENV=test`.

## How a rebuilt page ships

- One issue, one branch, one PR. The PR body starts with `Closes ENG-NNN`.
- The new page replaces the old one in the same PR: the controller switches to `layout "studio"`, and the old view, partials, Stimulus controllers, helpers and Sass that only that page used are deleted. Grep before deleting; something still in use stays.
- Keep routes and route helper names unless the issue says to change them, so links from pages not yet rebuilt keep working.
- No Bootstrap classes, no simple_form, no inline styles and no raw hex on a rebuilt page. If `docs/ui.md` is missing a component the page needs, add it to the `studio/` stylesheets and to `docs/ui.md` in the same PR.
- UI copy is French. Dates show as `dd/mm/yyyy`, times as `HH:MM`.
- Mobile first: build for 375 px, then check 768 px and desktop.

## Authorization

- Every action calls `authorize` or `policy_scope`, or `skip_authorization` with a reason.
- Role checks go in policies, never in controllers or views.
- Every client is visible to every role. Don't scope clients or services by role.

## Specs

- Every new controller action has request specs, every policy change has policy specs, every new model method has model specs, in the same PR.
- Update `spec/requests/role_access_spec.rb` whenever a route or its access changes.
- Delete the specs of deleted code. Don't weaken a spec that still describes kept behaviour.
- Never call the Fliip API; stub `FliipApi::Client` or `FliipApi::UserSyncer`.
- Pin time with `travel_to` before creating records that depend on dates (`before` above any `let!`).
- Stimulus is not specced. Say in the PR what you checked by hand in the browser.

## Database

- Schema changes follow `CLAUDE.md` « Schema changes ». Data migrations use local `Migration*` classes.
- Say in the PR if a migration locks a large table or can't be rolled back.

## Before opening the PR

- `bundle exec rspec`, `bundle exec rubocop`, `bundle exec brakeman -q` all pass.
- Check the page in a browser at 375 px and on desktop, for each role the issue names.
- Stage explicit paths only (never `git add -A`), push, open the PR. Never merge it.
