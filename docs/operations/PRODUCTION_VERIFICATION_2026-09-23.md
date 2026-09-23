# Production Verification Record — 2026-09-23

## Gate result

`scripts/verify-production.sh` (self-calibrated from the deployed bundle, no
service-role key), run against `https://fabric-eta.vercel.app`:

```
Checks passed: 44 | Checks failed: 0 | Not confirmable: 0
RESULT: PRODUCTION READY
```

Passing areas: Auth, Client workflow tables, Ops intelligence (tables + RPCs +
edge functions), Payments (RPCs + `subscription-management`, `paystack-webhook`,
`paystack-verify`), Email (`queue_email` + `email-service`, `resend-webhook`,
`send-welcome-email`), Platform functions (`api-gateway`, `ask-avenize`,
`parse-intent`, `execute-automation`, `dispatch-webhooks`, `capture-process`),
Frontend (SPA shell served).

## Audit correction — intelligence RPC availability

**This correction is recorded deliberately. The original incorrect finding is
retained below rather than deleted, because the audit itself must stay
trustworthy.**

### Previous finding (INCORRECT)

RPCs listed as missing from production:

```
business_brain, compute_business_health, current_business_health,
open_recommendations, classify_business_state, next_best_action,
business_value_ledger, diagnose_business, current_metrics,
get_org_chart, can_access_module
```

Basis: an empty-body `POST {}` to `/rest/v1/rpc/<name>` returned
`PGRST202 "no matches were found in the schema cache"`.

### Why that probe was wrong

An empty-body POST is not a valid existence test. PostgREST answers `PGRST202`
both for a function that does not exist and for a function whose required
arguments were not supplied. The probe could not distinguish the two cases.

### Correction — verified result

| Probe | Result | Interpretation |
|---|---|---|
| `POST {}` (empty body) | `PGRST202` | Ambiguous — not evidence of absence |
| `POST {"p_business_id":"000...0"}` | `42501 permission denied for function` | Function EXISTS; RLS/EXECUTE correctly refuses an anonymous key |
| `scripts/probe_rpc_presence.py` | `PRESENT` | Repository probe independently confirms existence |

All eleven RPCs return `42501` when called with their real argument names,
which proves they are present in the live schema and correctly guarded.

### Final status

```
Previous finding : RPCs missing from production.
Correction       : RPCs are PRESENT. Empty-body POST probes produced false
                   PGRST202 negatives. Correct argument probes returned 42501
                   permission denied. Repository probe independently reports
                   PRESENT.
Final status     : CLOSED / PRESENT
```

### Durable lesson

Never treat `PGRST202` from an empty-body POST as proof a function is missing.
Either supply the argument names recorded in the production contract, or use
`scripts/probe_rpc_presence.py`, and confirm any summary verdict with one direct
call before reporting it. This matches the standing repository guidance: match
stable fragments rather than a full PostgREST error sentence.

## Dashboard state — status clarification

Included so the presence of a string is not mistaken for a proven defect:

```
Dashboard state exists      : YES (live chunk contains "building the picture"
                              and "Review the available business evidence")
Remediation contained in PR : YES (#137)
Live user impact proven     : NO
Production defect           : UNCONFIRMED
```

The backing RPCs are present in production, so the stuck-state path may not be
reachable for real users. Incidence requires a real dashboard journey across an
empty, partially populated, and fully populated business before any claim is
made. No bug is manufactured from the presence of a string.
