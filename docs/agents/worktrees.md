# Worktrees

Work normally happens in the main checkout on a feature branch, with the normal databases (`studio_sante_active_development`, `studio_sante_active_test`) and `bin/dev` on port 3000. The steps below are only for when another agent is changing code in this repo at the same time.

`git worktree add ../studio_sante_active-eng-NNN -b paullanza/NNN-<slug> origin/main` sets the branch's upstream to `origin/main`: run `git branch --unset-upstream`, and push later with `git push -u origin <branch>`.

## Databases

Each worktree gets its own development and test databases before any `db:` task. `config/database.yml` hardcodes the names, but dotenv-rails loads per-environment files, so no code change is needed. All `.env*` files are gitignored.

1. `cp ../studio_sante_active/.env .env` (the Fliip and Mapbox keys).
2. `.env.development.local`: `DATABASE_URL=postgres:///studio_sante_active_engNNN_development`
3. `.env.test.local`: `DATABASE_URL=postgres:///studio_sante_active_engNNN_test`
4. Development database, as a copy of the main dev data: `createdb -T studio_sante_active_development studio_sante_active_engNNN_development`. It fails while anything is connected to the main dev database; then use `bin/rails db:prepare` instead.
5. Test database: `RAILS_ENV=test bin/rails db:prepare`
6. Check which database each environment hits before running anything: `bin/rails runner 'puts ActiveRecord::Base.connection_db_config.database'`, and again with `RAILS_ENV=test`.

## Dev server

`Procfile.dev` hard-codes port 3000. To run a worktree's server on its own port, build the CSS once (`bin/rails dartsass:build`) and run `bin/rails server -p <port> -P tmp/pids/server-<port>.pid`.
