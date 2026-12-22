# Production deployment defects

Three separate defects produced one outcome: production has served an unusable
application. They are tracked separately because each needs a different owner
and a different fix.

Status: 2026-12-21. Production artifact **broken** - serves
`placeholder.supabase.co`. Measured, not inferred.

## D1 - Prevention gap (closed)

The artifact gate could not detect an unusable bundle before 2026-10-08.

`verify:cloudflare-build` checked static pages, routing and configuration but
not whether the JS bundle carried a real Supabase configuration. A build with
empty variables passed every gate and published successfully.

- Introduced 2026-09-29 (b218f71, production workflow created)
- Fixed 2026-10-08 (5ae0522: scripts/lib/bundle-env.mjs + bundle assertion)
- Residual: nothing republished production after the fix.

## D2 - Deployment governance gap (corrected locally)

Documentation described an ungated publishing route.

`CLOUDFLARE_RELEASE.md` listed a bare `npx wrangler deploy --config
wrangler.jsonc` as the deploy command: no build, no verification. It also
contradicted `CLOUDFLARE_PRODUCTION.md` on whether Cloudflare Workers Builds is
the trigger.

- Current state: corrected locally - one route, wrapper, digest, reconciled docs.
- Residual: a bare wrangler deploy stays technically possible for any token
  holder; policy now forbids it and CI does not use it.

## D3 - Detection gap (open, owner Session 6)

Production served a broken application without an alert.

No monitor checked that the served bundle carries a real Supabase configuration
or that the project answers. An HTTP 200 from the shell was treated as health.
The artifact has been broken since before 2026-10-08.

Acceptance: bundle configuration check; Supabase auth health; backend
reachability; classification of DNS / configuration / auth-service /
application failures; alerting; and a deliberate negative control.

Available now: `scripts/verify-production-artifact.sh` (bundle configuration)
and `scripts/verify-production-auth.sh` (project answers). Neither alerts.

## Unresolved

The historical publishing mechanism is unresolved. The gated and ungated routes
were equally blind before 2026-10-08, so the deployment timestamp matters more
than the route. `scripts/cloudflare-deployment-forensics.sh` answers it
read-only, probing Workers Scripts and Audit Logs permissions separately.
