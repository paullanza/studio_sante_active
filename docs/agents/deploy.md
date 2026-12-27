# Deploys and background work

## Render

- The app runs on Render's native Ruby runtime, configured in the Render dashboard; there is no `render.yaml`.
- `bin/render-build.sh` runs migrations and seeds on every deploy, so seeds must be idempotent.
- There is one small web instance and no separate worker or cron service.

## Background jobs

- Solid Queue runs inside Puma, as threads on that same instance. Recurring jobs are in `config/recurring.yml`; Mission Control is at `/jobs`.
- Keep heavy work (full syncs, large exports, reports) in background jobs, never in a web request, and treat memory use as a design constraint.
