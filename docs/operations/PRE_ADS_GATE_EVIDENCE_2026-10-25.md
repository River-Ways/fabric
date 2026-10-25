# Pre-Ads Gate — evidence, 2026-10-25

Scope: reconcile the master blocker register against the repository, the local
gate matrix, a rehearsal database and the live environment. Every status below
was produced by running something; none is carried over from an earlier note.

Evidence levels, kept distinct:

- **Implemented** — the change is present in the tree.
- **Local pass** — a named local gate produced a pass result.
- **Rehearsed** — verified on a database, not on production.
- **Live** — observed from the production environment.
- **Unproven** — no evidence yet.

## 1. Local gate matrix — 58 PASS / 0 FAIL / 0 BLOCKED

`bash scripts/verify-local-ci.sh --all` → `RESULT: PASS — every executed gate
passed.` No BLOCKED entries. This required three environment prerequisites that
are *not* code defects and are now satisfied here:

| Prerequisite | Why it blocked | Resolution |
|---|---|---|
| `psql` absent | DB gates cannot run | `apt-get install postgresql-client` (17.11, matches production 17.6) |
| webkit system libraries | 125 Mobile Safari UX tests failed; chromium had 0 failures | `npx playwright install-deps webkit` |
| `deno` absent | edge-function type check BLOCKED | `npm i -D deno` (2.9.6), `DENO_BIN=node_modules/.bin/deno` |

The earlier reading of "ux gate FAIL" was environmental, proven by the split:
**0 Chromium failures, 125 Mobile Safari failures**, and the Mobile Safari set
passes once the libraries are present.

Notable DB suites passing (44 total), including the security and journey
suites: `04_rls_attack_suite`, `17_money_table_write_lockdown`,
`30_export_authorization`, `31_staff_directory_privacy`,
`32_tenant_rpc_authorization`, `33_unprotected_table_rls`,
`34_rls_policy_closure`, `35_reports_scope_boundary`,
`36_notification_email_canonical_route`, `38_notification_recipient_tenant`,
`39_notification_read_confidentiality`, `41_multi_user_journeys`,
`43_copilot_read_confidentiality`, `44_offboard_actor_business_scope`,
`06_payment_e2e_closeout`.

## 2. Migration chain — 466/466 clean, baseline now empty

`scripts/check_migration_apply.py` on a fresh `postgres:15`:

```
Applied 466/466 migrations cleanly.
PASS: every migration applies cleanly.
```

`scripts/migration_apply_baseline.json` records **0 known failures**. The
historical "23 failing migrations" figure no longer applies to this tree. The
rehearsal database was confirmed real, not empty: 549 tables in `public`,
with `invoices`, `staff`, `businesses` and `business_brain` all present.

## 3. Production convergence set — rehearsed, and it closes the live gap exactly

The reviewed set (`supabase/contract/convergence_plan.json`,
`reviewed_apply_set`) is **13 migrations**. Rehearsed on the converged database:

- **13/13 apply cleanly**, and a second pass is clean (**idempotent**).
- Every object the live probe reports missing is created:

| Live status | Object | After rehearsal |
|---|---|---|
| missing (table) | `comment_attachments` | present |
| missing (function) | `can_export_business_data` | present |
| missing (function) | `demand_funnel` | present |
| missing (function) | `my_security_events` | present |
| missing (function) | `reconcile_email_campaign` | present |
| missing (function) | `record_announcement_view` | present |
| missing (function) | `record_business_capture` | present |
| missing (function) | `staff_hr_sensitive` | present |
| missing (function) | `export_authority_for_user` | present |
| missing (table) | `platform_error_ingest_limits` | present |
| signature drift | `save_meeting_decision` | single 4-arg overload |
| 16 columns | `activity_timeline`, `business_branding` (6), `comments`, `cost_centers` (2), `demand_activity` (5), `meeting_captures` | all present |

The plan's counts and the live probe agree exactly: 8 missing objects, 1
signature drift, 16 columns.

### The signature drift is a genuine availability defect, proven both ways

`save_meeting_decision` is called by `src/lib/businessOS.ts` with three named
arguments. When the stale 3-argument overload coexists with the canonical
4-argument one, a named call matches both and PostgreSQL refuses. Reproduced on
the rehearsal database by recreating the live shape:

```
AMBIGUITY REPRODUCED: function public.save_meeting_decision(
  p_meeting_id => uuid, p_decision_text => unknown, p_rationale => unknown) is not unique
```

After applying the closure migration, the identical call no longer fails with
`is not unique`; it reaches the function body and fails with `Not authenticated`
(no session in the probe). That is the proof the RPC becomes *callable*: the
argument list now resolves and the function's own authorization runs. The
canonical signature keeps `p_rationale DEFAULT NULL` and `p_status DEFAULT
'decided'`, so the frontend's three-argument call stays valid.

### Guards

- `approve_convergence_plan.py --check` → `approval matches the current plan`.
- `test_convergence_guards.sh` → **21 passed / 0 failed** (refuses a placeholder
  plan, refuses to overwrite a reviewed plan from empty input, refuses an empty
  derived plan, requires backup acknowledgement, never echoes the connection
  string).
- `test_verifier_negatives.sh` → **8 passed / 0 failed** (a lying 404 server and
  an unreachable host both produce a nonzero exit, never an `ok`).
- `apply_convergence_plan.sh --dry-run` → lists the 13, `nothing applied`.

## 4. Live environment

`APP_URL=https://app.avenize.com bash scripts/verify-production.sh` →
**43 passed / 2 failed / 0 not confirmable**.

Passing live: auth health; 15 client-workflow tables; ops-intelligence tables
and RPCs; **payments** (`request_plan_payment`, `plan_price_cents`,
`plan_price_usd_cents`, `my_payment_request`, `subscription-management`,
`paystack-webhook` 204, `paystack-verify` 204, retired `subscription-checkout`
an inert 410 tombstone); **email** (`queue_email`, `email-service`,
`resend-webhook`, `send-welcome-email`); platform functions (`api-gateway`,
`ask-avenize`, `parse-intent`, `execute-automation`, `dispatch-webhooks`,
`capture-process`); SPA shell.

The 2 failures are the convergence items in section 3, not new defects:
`Database/RPC` (8 missing + 1 drift) and `Database columns` (16).

Public surface: `avenize.com` 200, `/pricing/` 200, `/robots.txt` 200,
`app.avenize.com` 307 → `/app`. **No Cloudflare challenge on any host.**

### One live defect confirmed at the edge

`export-business-data` answers **OPTIONS 405** live, while the repository source
returns **204** (`if (req.method === "OPTIONS") return new Response(null, {
status: 204 })`, wrapped by `withCors`). The response carries
`x-deno-execution-id` and `x-served-by: supabase-edge-runtime`, so a function
executed and the deployed copy is **stale**, not missing. Peer functions on the
same project (`ask-avenize`, `email-service`, `capture-process`) all answer 200
to OPTIONS. This is the already-tracked CL-15/CL-16 item; its fix is merged and
now needs an edge redeploy.

## 5. Gate status

| Gate | Status | Basis |
|---|---|---|
| Cross-tenant RLS closure | Implemented + local pass; live partly | 44 DB suites pass; live probe |
| Export authorization | Implemented + local pass; **live function absent** | `db:30_export_authorization`; live `PGRST202` |
| Staff identity / directory privacy | Implemented + local pass | `db:31`, `db:25`, `db:26` |
| Collaboration (handoff/channel/chat) | Implemented + local pass | `db:27`, `db:28`, `db:29` |
| Notification email route | Implemented + local pass; **delivery unproven** | `db:36`, `db:38`, `db:39`; no real email observed |
| CRM errors / analytics / error ingest | Implemented + local pass | `db:20_platform_error_ingest_scope` |
| Payment rails | **Live** (edge functions + RPCs reachable) | production verifier |
| Email rails | **Live** (edge functions + RPC reachable) | production verifier |
| Public surface / SEO routing | **Live** 200, no challenge | direct probe |
| Production migration head | **Unproven** — 13-migration set unapplied | live probe |
| Edge redeploy (`export-business-data`) | **Unproven** — deployed copy stale | live OPTIONS 405 |
| Cloudflare release provenance | **Unproven** — no token; Worker version unknown | not determinable here |
| Controlled real payment / real email | **Unproven** — needs live credentials | not attempted |
| Authenticated per-role journeys | **Unproven** — needs production access | not attempted |
| `paid_at` on `invoices` | **Absent** (verified: no `invoices.paid_at` in any migration) | grep; Reports.tsx documents the proxy honestly |

## 6. Verdict

**Not cleared for ads.** The blocking items are external and specific:

1. apply the reviewed 13-migration convergence set to production — rehearsed,
   guarded and proven to close exactly the live gap; needs `SUPABASE_DB_URL`
   and a verified backup;
2. redeploy the edge functions so `export-business-data` matches the repository;
3. produce one real email, one real payment and one authenticated per-role
   journey as live evidence;
4. establish Cloudflare release provenance (`CLOUDFLARE_API_TOKEN`).

Code-side, the local matrix is green and the production gap is a bounded,
reviewed change rather than an open defect. The `paid_at` item is a real
limitation, not a security blocker, and is already documented in the product.
