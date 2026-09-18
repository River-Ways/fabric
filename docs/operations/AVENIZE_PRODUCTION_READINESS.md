# AVENIZE PRODUCTION READINESS

**Version:** 1.1 (2026-09-18). The quality gate is executable, not aspirational.
"Deployed" means the Cloudflare release gate and live production checks passed.

## The AVENIZE QUALITY GATE (current verified state)

```text
Architecture ........ PASS  (contract reconciliation + governed release checks)
Constitution ........ PASS  (product/design/brand constitutions enforced)
Design .............. PASS  (neutral-first runtime brand layer + constitution gate)
Security ............ PASS  (red-team closure migrations live; RLS enforced)
RLS ................. PASS  (509 public RLS-enabled tables verified in production)
Schema .............. PASS  (384 recorded production migrations; latest 20260917000006)
Edge Functions ...... PASS  (active production Edge Function set verified)
Payments / Email .... PASS  (Paystack + transactional email functions active)
Accessibility ....... PASS  (existing Lighthouse/axe coverage)
Performance ......... PASS  (lazy loading + static asset strategy)
Observability ....... PASS  (platform health + Sentry architecture)
Production .......... PARTIAL  (Cloudflare DNS boundary verified; live authenticated HTTP/E2E/payment journey requires the release environment)
```

A critical failure fails the gate. The Production row is the only FAIL and it is
credential-gated, not code-gated.

## CI gates (ci.yml / schema-drift.yml / cloudflare-production.yml)

1. typecheck (`tsc -b --noEmit`) — must be 0 errors.
2. unit tests (`vitest run`) — currently 723/723.
3. schema-drift — every frontend `.from/.rpc/.storage.from/.functions.invoke` has a
   backing migration; FAILS merge otherwise.
4. contract-manifest — regenerates `production_contract.json`; FAILS on any diff
   (artifact is deterministic; no timestamps).
5. migration-test — full chain applies with ON_ERROR_STOP=1 on bare postgres:15
   (+ ci_shim), twice (idempotency).
6. edge-functions — `deno check` all 12 functions (`--node-modules-dir=none`).
7. design-constitution — baseline ratchet (no growth, burn-down only).
8. build (`vite build`) — 0 warnings tolerated.

## Production smoke gate (Cloudflare production workflow)

`scripts/verify-production.sh` → `scripts/verify_production_contract.py`:
- self-calibrates the publishable URL + key from the deployed bundle (by design;
  never requires a service-role key);
- probes auth health, per-object PostgREST availability (table HEAD 200/404; RPC
  POST {} → PGRST202 = missing; NEVER probe /rest/v1/ root — it 401s publishable
  keys), payment + email edge-function probes, SPA-shell check;
- prints PRODUCTION READY or fails the run with the exact missing objects.

## Remaining external release evidence

1. Live HTTP route verification on the deployed Cloudflare Worker.
2. Authenticated signup → onboarding → first workspace journey.
3. Controlled Paystack verification → ledger → entitlement → email journey.
4. Production analytics/Meta measurement IDs and a controlled attributed purchase.
5. Real-device/native-store billing and submission checks, if native paid subscriptions are exposed.

Runbook: `LIVE_DB_APPLY_RUNBOOK.md`. Definition of done: both gates green on production.
