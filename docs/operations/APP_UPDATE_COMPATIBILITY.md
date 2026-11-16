# Avenize client update compatibility

A deployment must not force an active user out of an in-progress workflow.

## Delivery contract

- Cloudflare Worker version promotion is the atomic deployment boundary for the Worker and its static asset version.
- Content-hashed `/assets/*` files remain immutable; the authenticated app shell and `/build-info.json` are served with `no-store` cache headers.
- Each production build embeds its Git commit SHA and emits the same value in `/build-info.json`.
- Signed-in clients check the build identity every five minutes and when a visible tab regains focus or connectivity.
- A newer build produces an accessible, dismissible notice. It never reloads automatically. The user chooses when to refresh.

## Compatibility contract

- A running client must remain compatible with the server/API during the period in which a user may defer refresh.
- Database and API changes follow expand → migrate → contract: add compatible fields/endpoints first, migrate data and clients, then remove obsolete contracts only after old clients are no longer supported.
- Never make a release depend on users refreshing immediately to avoid data loss or authorization failure.
- Update-check failures are advisory and must not affect authentication, navigation, saving or any business workflow.
- Do not clear browser storage, service-worker registrations or application caches as a routine update mechanism.

## Verification

- Component tests cover signed-out users, matching and newer builds, dismissal and failed probes.
- Worker routing tests ensure `/build-info.json` is served from the current app asset version with no-store caching.
- Release verification must still confirm the deployed Worker version and live endpoints; a successful source build is not production evidence.
