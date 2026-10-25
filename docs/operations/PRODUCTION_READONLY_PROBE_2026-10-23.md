# Production read-only probe — 2026-10-23 (no writes, no new credentials)

Action 2 evidence, obtained without a new credential and without any production write.

## Route

`scripts/verify-production.sh` self-calibrates the Supabase URL and a **publishable**
key from the deployed bundle. That path needs no secret and is bounded by RLS, so it
was used instead of waiting for a service-role credential.

| Item | Value |
|---|---|
| Capture (UTC) | 2026-10-23T20:20Z – 20:34Z |
| Public surface | `avenize.com` 200, `app.avenize.com` 307 (live) |
| Bundle | `/assets/index-CEYPXjZy.js` (unchanged since the 2026-10-22 probe) |
| Supabase project | `kgsgqvatyleetyquffya.supabase.co` |
| Key class | `sb_publishable_…` (public, RLS-bounded) |

Only `scripts/probe_convergence_state.py` was run: 11 HTTP calls, **all GET**, no
POST/PATCH/PUT/DELETE anywhere in the file. It rewrote
`supabase/contract/verification_report.json` at 20:30:23Z and the result was
**byte-identical to the committed report**, so the figures below are live rather than
quoted from a stored file.

## Live result — the drift is widening

```
drift present: missing=100 signature_drift=2 column_drift=16 edge_missing=1
```

The ledger records **97** missing for 2026-10-22. It is now **100**: the gap grew by
three objects in a day. This is expected and worth stating plainly — the contract is
the *candidate's* object set, and every migration the candidate adds that production
does not have widens the gap. Production is not decaying; the candidate is moving
further ahead of it. "Applies cleanly" is still not "converged".

## What this proves, and what it does not

**Verified against production (read-only, live):**

- 100 contract objects absent, 2 signature drifts, 1 edge function missing.
- `maxkb-knowledge` absent (CL-04, optional by design).
- `export-business-data` DEPLOYED but BROWSER-UNREACHABLE — `OPTIONS` returns no CORS
  preflight, reproducing CL-19/CL-20 on the live host. The export boundary is still
  PARTIAL (CL-21).

**Not confirmable through this route — do not read it as verified:**

- `column_drift=16` is carried from the committed report, not re-measured now. The
  column verifier exits 2 ("inconclusive — reached no column") with a publishable key:
  600 probed, `ok=0`, `unknown=584`, `drift=16`. Confirming it needs the service-role
  key.
- `missing=100` counts objects the *publishable* key can see. Objects only visible to
  a service role are in the 109 "unknown", so 100 is a floor, not a total.
- Nothing here is ACL parity, grant state, or a production backup restore.

## Authorization

Read-only, GET-only, public key, no production write, no DDL/DML, no webhook replay,
no subscription or entitlement change. The freeze holds.

`scripts/verify-production.sh` additionally issues three **anonymous, empty-body** POST
authorization probes (`handler_operational_intelligence_event` with `p_event_id: null`,
`subscription-checkout` with `{}`, `queue_email` with `{}`). They exist to confirm the
endpoints *reject* an anonymous caller and cannot create data, but they are POSTs, so
they were not run under this authorization. Running them, or the service-role column
probe, needs the owner's explicit go-ahead.
