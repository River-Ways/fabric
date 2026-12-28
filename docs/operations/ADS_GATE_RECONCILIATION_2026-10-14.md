# Ads-Gate Reconciliation — 2026-10-14

Reconciles the external closeout register against the actual repository and the
live production environment. Every row states what was checked and how.

Evidence rule (unchanged): **Implemented** = the change is present in the tree.
**Passed** = a named check produced a result. **Deployed** = observed from the
live environment. These are different statuses and are not conflated below.

## 1. Pull-request state — the register's "open" rows were stale

| PR | Register said | Actual (verified) |
| --- | --- | --- |
| #481 security / RLS / identity / collaboration | open, unmerged | **merged** at `64ed04ba` |
| #484 CRM errors / analytics / error ingest | open, unmerged | **merged** at `23d8d376` |
| #485 (not in register) platform_error_events grants | — | **merged** at `3c27efbd` |
| #486 notification email canonical route | open draft | **merged** at `24b6ec33` |
| #483 marketing redesign | open | open, not draft (unchanged) |

Verified with `git merge-base --is-ancestor <sha> origin/main` and the pull
request API, not from the register text.

## 2. Security workstream — implemented in `main`, only partly live

Present in `main`:

- `zzzzzzzzzzzzzzzzzzzzzzz_unprotected_table_rls_closure.sql`
- `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql`
- `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql`
- `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql`
- the staff-directory privacy closure

Live probe (publishable key, self-calibrated from the deployed bundle; **real
parameter names** — an empty-body probe returns `PGRST202` for any function
with required parameters and cannot show absence):

| Object | Live result | Reading |
| --- | --- | --- |
| `assert_business_access(p_business_id)` | `401 / 42501` | **exists** (RLS deny) |
| `log_platform_error(...)` | `401 / 42501` | **exists** (RLS deny) |
| `list_exportable_business_tables()` | `401 / 42501` | **exists** |
| `export_authority_for_user(p_user_id)` | `404 / PGRST202` | **not deployed** |
| `can_export_business_data(p_business_id)` | `404 / PGRST202` | **not deployed** |
| `platform_error_events` (table) | `401` | exists, RLS deny |
| `platform_error_ingest_limits` (table) | `404` | **not deployed** |
| `recognition`, `business_health_scores` | `401` | exist, RLS deny |

So the merged security chain is **partly applied**: the RLS closures and the
tenant/error-ingest functions are live, but the two export-authorization
functions and the ingest-limits table are not.

### Export authorization — fail-closed, so the gap is availability not exposure

`supabase/functions/export-business-data/index.ts` calls
`can_export_business_data` and, on error, returns
`{ ok: false, error: "authorization_check_failed" }` with status **500**. It
does **not** fall through to the export. The missing function therefore denies
export (a broken feature) rather than permitting it (a leak). This is the safe
failure direction, and it means the register's "authoritative role-based export
permissions: open — implement" row is now: **implemented and merged; the live
function is pending the production migration apply.**

## 3. Notification email — a silent production failure, now fixed and merged

`notify_email_channel()` posted to a deleted project
(`avnenzpwqcnqvxwvtsqb.supabase.co`, no DNS record) and a deleted edge function
(`send-email-notification`, 404). `notifications.channel` defaults to `both`, so
email-channel notifications were discarded while the in-app bell kept working.
No error surfaced because the call is wrapped in `EXCEPTION WHEN OTHERS` and
`net.http_post` is fire-and-forget.

Fixed in #486 (`24b6ec33`): the fan-out now uses the canonical rail
(`queue_email → email_events → email-service → Resend`). Adversarial review of
the first commit found two further defects, both fixed before merge:

1. the preference check read only the master `email_enabled` switch, so a user
   who had switched a **category** off (`email_tasks`, `email_payments`, …)
   would still have been emailed — the preference UI toggles per category;
2. `email_sent` was never set, leaving the trigger's own guard inert.

`tests/database/36_notification_email_canonical_route.sql` now has 11
assertions; the negative control (restoring the dead function) fails the suite.

**Still not proven:** no real email has been observed arriving. That needs the
production migration applied and Resend configured.

## 4. Contract manifest — stale on `main` (real defect, fixed)

Regenerating the committed contract manifest on a clean `origin/main` produces
a diff, so the `supabase.contract.deterministic` gate fails on any branch cut
from that commit. Cause: #484 merged without regenerating the generated
artifacts. The diff adds `platform_error_ingest_limits`, re-points
`platform_error_events`, and drops `user_activity_daily`. Regenerated
deterministically in #486.

## 5. Local verification (this reconciliation)

`scripts/verify-local-ci.sh --all` on the reconciled tree: **47 PASS / 0 FAIL**,
1 BLOCKED (`edge functions` — deno not installed locally; CI installs it).
This includes the merged security suites (`25`–`35`) and the new `36`.
Unit tests, production build, UX (chromium + Mobile Safari), schema drift,
design/UI constitution, pricing constitution and governance all pass.

## 6. Live deployment lane

- `avenize.com` → **200**; `app.avenize.com` → **307** to `/app`. Basic
  reachability only.
- The deployed bundle (`assets/index-BJABjYNg.js`) contains the error-boundary
  and platform-error-capture work, so the #484 frontend is live.
- The active Cloudflare Worker version and its commit are **not determinable**
  from this environment (no `CLOUDFLARE_API_TOKEN`), so release provenance
  remains **unproven**.
- GitHub Actions still allocates no runner (`runner_id: 0`, `steps: 0`), so CI
  cannot produce evidence; the local route stands in for it.

## 7. Ads-gate status

| Gate | Status | Basis |
| --- | --- | --- |
| Cross-tenant RLS closure | **Implemented + merged; live partly** | migrations in `main`; live probe |
| Staff identity flags | **Implemented + merged** | migrations in `main` |
| Export authorization | **Implemented + merged; live function pending** | tree + live `PGRST202` |
| Collaboration (HD/MSG/LC/COL/NTF) | **Merged; production proof pending** | #481 in `main` |
| Notification email | **Fixed + merged; delivery unproven** | #486 in `main` |
| CRM errors / analytics / error ingest | **Merged; live ingest partly applied** | #484 in `main`; live probe |
| Contract manifest | **Fixed** | deterministic regeneration |
| Cloudflare release provenance | **Unproven** | no token; Worker version unknown |
| Production migration head / edge fns | **Unproven / partly applied** | live probe |
| Marketing redesign (#483) | **Open** | not merged |
| Paid `paid_at` / refund / reversal | **Open** | `invoices` has no `paid_at` |
| Paystack end-to-end, entitlements | **Unproven** | needs live credentials |
| Authenticated per-role journeys | **Unproven** | needs production access |

## 8. Verdict

**Not cleared for ads.** The blocking items are external, not code:

1. apply the pending migrations to production (the export-authorization
   functions and the ingest-limits table are live-missing);
2. deploy/confirm the Cloudflare Worker version and the edge functions;
3. produce one real email, one real payment, and one authenticated per-role
   journey as evidence.

The remaining code-side gaps are #483 (marketing) and `paid_at`. Neither is a
security blocker.


## 9. Current master workstream update — 2026-12-28

This section supersedes stale open/closed assumptions above where newer PR
evidence exists. It does not convert implementation into deployment proof.

**Controlled integration:** PR [#1156](https://github.com/River-Ways/fabric/pull/1156),
branch `feat/avenize-experience-trust-retention-v1`, current head
`50d11070e330125d114b550a9f720c9d0179e52a`. PR remains draft and unmerged.

### Public-booking anonymous-access closure

Implemented in the controlled branch; exact-head verification is pending:

- Public booking page catalogue reads now call
  `get_public_booking_page`; availability reads call
  `get_public_booking_availability`; booking writes continue through
  `book_appointment_by_slug`.
- Availability RPC returns only slot-availability booleans, not appointment
  rows, client details, staff IDs, or booked intervals.
- The closure migration revokes anonymous/PUBLIC table privileges on the
  booking data surfaces, removes legacy anonymous booking policies, and
  grants only the scoped RPC execution paths.
- The booking write RPC validates staff membership against the selected
  business, preventing cross-tenant staff identifiers from being accepted.
- The calendar date is preserved in the viewer's local timezone; the browser
  sends candidate start instants for server-side availability evaluation.
- The page's data-loading callbacks now use stable React callback dependencies.

A prior fresh-database run reached the security-invariant checks and logged
successful anonymous-surface assertions, but that run was cancelled when a
new commit superseded it. **Do not count that as a current-head pass.** The
workflow set for head `50d1107` is queued/in progress; record its final named
results before certifying the closure.

### Ordered open work register

| Priority | Workstream | Status / evidence required |
|---:|---|---|
| 1 | Public booking RLS closure | Implemented; exact-head fresh migration chain + anonymous security-invariant pass pending |
| 2 | Public booking regression | Exact-head typecheck, lint, unit/UI journey and slot/timezone tests pending |
| 3 | Generated governance artifacts | Operationalization still reports generated manifest drift; reconcile index/RPC manifests and any other generated outputs against the exact current migration tree |
| 4 | Source security review | Semgrep, Android/MobSF and secret-scan findings require exact-head triage; no blanket suppressions |
| 5 | Preview and live reachability | Cloudflare Managed Challenge remains an external verification blocker; do not bypass or alter production controls |
| 6 | Payment and entitlement proof | Real provider transaction and entitlement lifecycle evidence absent; no test payment or customer mutation without explicit approval |
| 7 | Independent certification | Not certified; production release remains blocked |

### Release boundary

No production migration was applied, no Cloudflare/Vercel cutover or DNS
change was made, and no payment or customer-data operation was performed.
The Vercel Free/Hobby constraint remains in force. A green source-level check
does not establish live deployment, provider delivery, payment success, or
ads readiness.
