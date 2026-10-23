# Live DB Apply Runbook — project `kgsgqvatyleetyquffya`

**Why this exists:** the live database was hand-managed and has never had the
repo migration chain applied through `supabase db push`. The deployed frontend
(2026-08-20 build) now talks to dozens of objects the live DB does not have.
The browser console shows this as 404 / 400 / 406 / PGRST202 noise. Supabase
Auth itself is healthy — every failure below is schema drift.

## Probed live state (2026-08-20, via publishable key — re-probed same day: UNCHANGED, chain still not applied)

| Object | Live state | Consequence |
|---|---|---|
| `staff.active` | **missing** (legacy `is_active` exists) | every `active=eq.true` query → 400 |
| `staff.member_kind` | **missing** | member-kind filters break |
| `staff.email`, `staff.job_title` | present | — |
| `businesses.organization_id` | present | — |
| `businesses.slug` | **missing** | public booking link lookup breaks |
| `leave_requests` | exists (hand-built) but **anon 42501 + 400 on `business_id`/`status`/`start_date` filters** — shape diverged from the chain | leave dashboards → 400 |
| `claims`, `kpi_metrics` | present | — |
| `email_campaigns`, `user_workspace_selections`, `usage_events` | **missing tables** (PGRST205) | marketing page, workspace selection, telemetry → 404 |
| `create_business_and_owner` | **missing** | **new users cannot onboard** |
| `check_auth_rate_limit`, `log_security_event` | **missing** | rate limiting + security events dead (frontend fails open) |
| `business_brain`, `current_metrics`, `open_recommendations`, `business_value_ledger`, `profitability_leakage`, `can_access_module` | **missing** (PGRST202) | entire intelligence layer → 404 |
| `get_current_staff` | exists, anon denied (correct) | — |

**Chain gap found + fixed (2026-08-20):** `leave_requests` is only ever
`CREATE TABLE IF NOT EXISTS` (002/032/039) — a no-op against the hand-built
live table, so the chain alone would NOT have fixed the 400s. Migration
`zzzz_live_schema_reconcile.sql` (sorts last, idempotent, tested on
postgres:15 against both a simulated divergent live shape and the fresh
chain) additively adds the missing `leave_requests` columns, backfills
`business_id` from the staff row, normalizes the status CHECK (NOT VALID so
legacy rows don't block it), grants the table to `authenticated`, backfills
`staff.active` from legacy `is_active` (deactivated users stay deactivated),
and backfills `businesses.slug` from the name.

## Step 1 — production apply is currently blocked

**Do not run `scripts/apply_migrations_live.sh`. It is retired and exits
nonzero without connecting to or modifying production.** Its former behavior
replayed the entire historical migration directory, allowed partial commits,
retried partially committed files, and could exit zero after failures.

The only eligible future path is the reviewed, pinned convergence workflow:
1. Complete an independently verified encrypted backup and isolated restore,
   including Storage object bytes (CL-21).
2. Collect fresh read-only production contract and column-drift evidence.
3. Generate and review the exact bounded migration set, dependencies, and
   checksums; reconcile CL-12/CL-53 scope before approval.
4. Rehearse that exact set on the durable PostgreSQL 17/PostGIS environment
   with production-faithful ACLs and non-superuser RLS tests.
5. Obtain explicit production-write authorization.
6. Use `scripts/validate_convergence_plan.py` and
   `scripts/apply_convergence_plan.sh` only after every prerequisite passes.

Do not use a historical glob, retry a partially committed migration, or infer
production success from a process exit code alone. Production remains frozen
until the owner authorizes the reviewed change.

## Step 2 — verify

```bash
export SUPABASE_ANON_KEY='sb_publishable_...'   # Project Settings → API keys
scripts/verify_live_db.sh
```

Every line should print `ok`. Then reload the app: the 404/400 console noise
should be gone, onboarding should complete, and the Brain cards should
populate.

## Step 3 — reconcile the orphaned account(s)

The console shows user `361710ac-33e5-4793-95b6-291e4e6b0253` querying with
business `f2d580d1-de71-4a6c-825e-2d907150886f` while their own staff lookup
returns **0 rows** (the 406). That means an authenticated user with a business
reference but no `staff` row — membership resolution (correctly) says
`onboarding_required`, but re-running onboarding would create a **second**
business. After Step 1, run in the SQL editor:

```sql
-- 1. Confirm the gap
SELECT id, user_id, business_id, role, active FROM public.staff
 WHERE user_id = '361710ac-33e5-4793-95b6-291e4e6b0253';
SELECT id, name FROM public.businesses
 WHERE id = 'f2d580d1-de71-4a6c-825e-2d907150886f';

-- 2. If the business exists but no staff row: restore membership
INSERT INTO public.staff (business_id, user_id, name, email, role, member_kind, active)
SELECT 'f2d580d1-de71-4a6c-825e-2d907150886f',
       '361710ac-33e5-4793-95b6-291e4e6b0253',
       COALESCE(u.raw_user_meta_data->>'full_name', 'Owner'),
       u.email, 'owner', 'owner', true
FROM auth.users u
WHERE u.id = '361710ac-33e5-4793-95b6-291e4e6b0253'
ON CONFLICT DO NOTHING;
```

(Adjust names/ids if more than one account is affected — run the diagnostic
query for each.)

## Notes

- After the chain is applied, `zzz_auth_protocol_repair.sql` guarantees the
  final definitions of the auth RPCs win (it is alphabetically last on
  purpose).
- `pg_cron`/`pg_net` jobs are guarded no-ops; enable the extensions in
  Dashboard → Database → Extensions for the scheduled jobs (metrics refresh,
  digests, detectors) to run.
- Edge functions are deployed separately from DB migrations
  (`supabase functions deploy`) — the console errors above are all DB-side,
  but the newer edge functions (`capture-process`, `webauthn`, `api-gateway`)
  will also need a first deploy if they have never been pushed.

## Current drift baseline (2026-08-23, contract probe via publishable key)

The Production Contract comparator (`scripts/verify_production_contract.py`,
probe mode) reports the live project as:

- **129 frontend-referenced objects OK / 305 missing / 0 signature drift**
  (105 tables + 2 views + 191 functions + 7 storage buckets)
- **11 of 12 edge functions missing** (only `paystack-webhook` is deployed,
  and verified healthy: OPTIONS → 204, unsigned POST → 401 from its own
  HMAC check — i.e. platform JWT is correctly OFF and the signature gate
  works. The other 11 need a first deploy via
  `scripts/deploy_edge_functions.sh`, which sets the correct per-function
  JWT policy)

> Detection fix (2026-08-23): an earlier probe matched the exact sentence
> "no matches found in the schema cache", but this PostgREST version says
> "no matches **were** found" — a false-negative that hid 191 missing
> functions (reported as 320 ok / 114 missing). Detection now matches the
> stable fragments / the PGRST202 code.

## Step 4 — deploy edge functions + secrets (after Step 1)

```bash
export SUPABASE_ACCESS_TOKEN=<dashboard → Account → Access Tokens>
bash scripts/deploy_edge_functions.sh          # all 12, correct JWT policy per function

supabase secrets set \
  PAYSTACK_SECRET_KEY=sk_live_... \
  RESEND_API_KEY=re_... \
  EMAIL_FROM="Avenize <hello@avenize.app>" \
  RESEND_WEBHOOK_SECRET=whsec_... \
  APP_URL=https://app.avenize.com \
  EMAIL_SERVICE_CRON_SECRET=<random> \
  PLATFORM_HEALTH_CRON_SECRET=<random> \
  --project-ref kgsgqvatyleetyquffya
```

## Step 5 — production contract + E2E gates (the definition of "done")

```bash
bash scripts/verify-production.sh   # objects: expect PRODUCTION READY
bash scripts/e2e-production.sh      # journeys: expect E2E READY
```

`verify-production.sh` self-calibrates the publishable URL+key from the
deployed bundle, so no credentials are needed for the object gate. The deploy
workflow runs it on every production deploy — it stays RED until Steps 1–4
are complete. That is the gate working as intended.

`e2e-production.sh` exercises the real journeys (signup → onboarding →
membership → dashboard intelligence → manual + Paystack payment rails →
email rail → frontend). With email confirmation enabled, pass a confirmed
test account for the authenticated steps:

```bash
E2E_EMAIL=... E2E_PASSWORD=... bash scripts/e2e-production.sh
```

## Latest live probe — 2026-08-27 (authoritative frontier)

Re-probed live (publishable key, apikey-only) before any further apply. The
live DB is PARTIALLY migrated / hand-managed — NOT a clean application of the
repo chain. Exact findings:

| Signal | Live result | Verdict |
|---|---|---|
| Auth `/auth/v1/health` | 200 | PASS |
| `plan_price_cents('starter','monthly')` | returns `1500000` | EXISTS + correct |
| `request_plan_payment(...)` | rejects non-member ("Not a member of any business") | EXISTS; membership gate working |
| `resolve_current_user_context` | 42501 (anon denied) | EXISTS (auth-gated) |
| `get_current_staff` | **42501 to anon** even after some grants | **BLOCKER: LIVE NEEDS `20260825180000_live_gaps_repair.sql` (grant EXECUTE to anon/authenticated). Until applied, every RLS table read fails 42501.** |
| `queue_email` (22170000) | **ABSENT** | Email subsystem `20260822170000` NOT applied |
| `transactional_email_templates`, `email_events` | ABSENT | same |
| `budgets`, `user_goals`, `user_pinned_items`, `user_ai_memory`, `cost_centers`, `workflows`, `activity_timeline`, `approval_actions` | ABSENT | later-chain tables pending |
| `governance_overview` (25160000) | EXISTS | live ≥ `20260825160000` |
| Edge functions deployed | only `subscription-management`, `paystack-webhook`, `paystack-verify` | 9 of 12 MISSING (all email + ask-avenize + parse-intent + capture-process + api-gateway + webauthn + execute-automation + platform-health-check + dispatch-webhooks) |

Overall production contract gate (CI `verify-production.sh`, HEAD 65f2c06):
**Database/RPC FAIL — ~218 frontend-referenced objects missing / 0 drift**;
**Payments PASS** (3 payment edge fns deployed, money RPCs present);
**Email FAIL** (queue_email + email-service + resend-webhook missing);
**Auth PASS**; **Frontend PASS**.

### Interpretation for Steps 1–5
- The full 214-file chain applies CLEAN to fresh postgres:15 (verified
  locally 2026-08-27: 214/214 OK); the migration path itself is sound.
- Live is stuck around `20260825160000`–`20260826190000` (partial): Step 1
  (`apply_migrations_live.sh`) will reconcile the rest. Live DB apply +
  Step 4 edge deploys + Step 5 gates are the ONLY remaining path to PRODUCTION
  READY. All are credential-gated (`SUPABASE_DB_URL`, `SUPABASE_ACCESS_TOKEN`,
  plus secrets PAYSTACK_SECRET_KEY/RESEND_API_KEY/EMAIL_FROM/
  RESEND_WEBHOOK_SECRET/APP_URL).
- Note: `resolve_current_user_context` existing on live while earlier objects
  are absent confirms the live DB was applied out-of-order / selectively —
  do NOT assume presence of any object; trust the apply + the gates.
