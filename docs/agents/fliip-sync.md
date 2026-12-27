# Fliip sync

How the app mirrors Fliip, and what to keep in mind when changing it. The API itself (endpoints, response shapes, quirks such as the paging cap and encoding) is documented in `docs/fliip_api/README.md`; check response shapes there before changing the sync. Why the sync runs the way it does: `docs/adr/0001-fliip-sync-jobs.md`.

## Fliip's records are read-only here

- `FliipUser`, `FliipService` and `FliipContract` mirror Fliip records, keyed by Fliip's id (`remote_id`). The next sync overwrites their Fliip fields, so never edit them locally, and don't add editable local fields on top of Fliip-owned columns.
- Clients and Fliip staff are both `FliipUser`s. Tell them apart with `staff?` (a `user_role` other than `"user"`); there is no separate column.

## How the sync behaves

- `FliipApi::Client` is the only HTTP layer (timeouts, retries, paging). It raises `FliipApi::NotFound` (unknown user) or `FliipApi::Unavailable`, and never returns `[]` on failure. Treat `Unavailable` as "unknown", never as "no data".
- `FliipApi::UserSyncer` fetches everything for a user before writing anything. Records Fliip stopped returning are flagged with `missing_from_fliip_at`, never deleted, and missing `ServiceDefinition`s are created with 0/0.
- A flagged service, or one whose client is flagged, can't be booked.
- Entry points: the client page's refresh (`UserSyncer#call_by_remote_id`), the booking page's « refresh clients » (`NewClients`), `FliipRecentSyncJob` (hourly) and `FliipFullSyncJob` (nightly, and the « Synchronisation Fliip » page's button). The jobs raise at the end when a user failed, so failures show in Mission Control and on that page.
- `bin/rails fliip:sync` runs a full sync into the local database.

## Specs

The Fliip API is never called in specs, and WebMock blocks outside calls. `Client` specs stub HTTP with WebMock; everything above it stubs `FliipApi::Client` or `FliipApi::UserSyncer` with an `instance_double` (see `spec/services/fliip_api/user_syncer_spec.rb`).

## Trying the API by hand

- Write API experiments as Ruby scripts, not bash, and save their output next to the script.
- Non-UTF-8 text in a response once crashed the Rails logger silently and hid the real error. If logs go missing during Fliip work, suspect encoding before the logger config.
