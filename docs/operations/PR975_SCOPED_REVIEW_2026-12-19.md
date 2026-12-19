# PR #975 — scoped review at `e5adff5`

Scope: review only. No deployment, no production migration, no secret change, no
hook repoint. Every claim below names its evidence or is marked unproven.

## 1. Diff inventory — three unrelated concerns in one PR

`git diff --stat origin/main...HEAD` → 28 files. They belong to three changes
that should be reviewed, and merged, separately:

| Concern | Files | Risk |
|---|---|---|
| Auth email hook receiver | `supabase/functions/auth-email-hook/`, `_shared/authEmailHook*.ts`, `20261219120000_*.sql`, 2 test files | New production component; unreleased |
| Dependency + gate cleanup | `package.json`, `package-lock.json`, `deno.lock`, `.github/workflows/dependency-review.yml`, `index.html` | Shipped code and CI config |
| Docs / bundle guard | `scripts/guard-published-bundle.mjs`, `scripts/lib/bundle-env.mjs`, `scripts/verify-production-auth.mjs`, registers | Build behaviour and operations docs |

Passing auth tests must not approve the other two. Recommendation in §8.

## 2. Permissions verified against the deployed schema

Checked against the live project, not assumed:

| Assumption | Measured |
|---|---|
| Roles exist | `anon`, `authenticated`, `service_role` present |
| Default ACL for functions in `public` | **none** — only the implicit PostgreSQL `PUBLIC` EXECUTE applies to a new function |
| Existing function grants | `get_current_staff`, `compute_business_health`, `business_brain` → `{postgres, service_role, authenticated}`, no `PUBLIC`, no `anon` |
| `anon` execute on an existing RPC | `false` |
| `service_role` bypasses RLS | `rolbypassrls = true` — required, because the ledger table has RLS on and no policies |

Consequence: revoking from `PUBLIC` is **necessary**, not defensive. Revoking
only from `anon`/`authenticated` leaves the default in place — the defect found
during implementation. The migration now revokes `PUBLIC` first, then the named
roles, then grants `service_role` only, which matches the pattern the schema
already uses.

Verified on postgres:15: applies twice cleanly; `anon` denied; `authenticated`
denied; `service_role` allowed; `attempts` 1 → 1 (duplicate) → 2 (after failure)
→ 3 (after stale claim).

## 3. `200 {ledgerWrite:'failed'}` — semantics, observability, duplicate risk

Behaviour: the provider accepted the message, the ledger write failed twice, the
handler answers `200` and logs `ledger_write_failed`.

Why: answering non-200 asks GoTrue to retry, and the retry re-sends an email the
user already received. A visible duplicate is worse than an invisible bookkeeping
lag.

**Duplicate-delivery window, stated exactly.** The row stays `claimed`. For 10
minutes a retry is treated as `duplicate` and does not resend. After 10 minutes
the claim is stale and a retry **will** resend. So the exposure is: a failed
ledger write followed by a GoTrue retry more than 10 minutes later.

Observability gap found in review and closed: the condition was visible only in
the function log. The migration now adds
`public.auth_email_hook_delivery_health` — aggregate counts per status, a
`stale_claims` counter, `max_attempts` and timestamps, with no recipient
addresses. Granted to `service_role` only; `anon` is denied (verified).

Operational check:
```sql
select * from public.auth_email_hook_delivery_health;
```
A non-zero `stale_claims` is the signal that deliveries were claimed but never
confirmed. It should be alarmed on after the hook goes live.

## 4. Remaining bundle, reviewed on its own merits

**Dependency changes.** `vercel` devDependency removed — verified unused: the
only CLI invocation is `avenize-control-plane.yml`, which runs `npm i -g vercel`
at runtime. Advisory count 44 (3 critical, 29 high) → 2 moderate, 0 high.
`deno.lock` npm entries 795 → 500 as a consequence; re-running `deno check`
produces no diff, so the lockfile is deterministic.

**`dependency-review`.** The previous config failed on its own invalid
`deny-licenses`, so the check never ran. Repaired and observed executing
(job `155666317044`).

**Bundle guard — one open assumption.** `publishingEnvironment()` decides whether
to enforce by reading `WORKERS_CI` or `CF_PAGES`. If Cloudflare's build does not
set one of those, the gate silently skips and we are back to publishing an
unconfigured artifact. This is a single point of failure controlled by the
publisher's environment, not by the repository.
Action: confirm the variable is present in the `avenize` Worker build, or add an
explicit `PUBLISHING=1` to the Worker's build command. Until confirmed, treat the
guard as unproven protection rather than a guarantee.

**Year-end register.** Documentation only; no runtime effect.

## 5. GoTrue compatibility test plan (live version `v2.200.0`)

Measured: `GET /auth/v1/health` → `{"version":"v2.200.0","name":"GoTrue"}`.

Before repointing the hook, verify against this version:

1. **Signature** — capture one real delivery and confirm the signed content is
   `${webhook-id}.${webhook-timestamp}.${body}` with HMAC-SHA256 over the raw
   body, and that the secret is the `v1,whsec_…` value shown in the dashboard.
2. **Payload shape** — record the actual keys for `signup`, `recovery`, `invite`,
   `magiclink` and `email_change`; confirm `token_hash`, `redirect_to`,
   `site_url`, `email_action_type`, and for secure change `token_hash_new`.
3. **Secure email change** — confirm whether this project sends one delivery with
   both tokens or two separate deliveries; the receiver handles both, but the
   assumption must be observed, not inferred.
4. **Response contract** — confirm `200` with a JSON object is accepted and that a
   non-200 triggers a retry (needed for the idempotency design to matter).
5. **Retry behaviour** — force one `500` and observe the retry timing, which sets
   the real exposure window for a failed ledger write.
6. **JWT policy** — confirm the function receives the request with platform JWT
   verification disabled.

Any divergence found here is a code change, not a configuration workaround.

## 6. Production boundaries

Unchanged. No deployment, no migration applied to the live database, no secret
written, no hook repointed. The existing (failing) hook remains in place.

## 7. Proof ledger — reported separately

| Proof | Status | Evidence |
|---|---|---|
| Implementation | **evidenced** | 1417/1417 tests, 36 hook tests (18 renderer + 18 handler), `deno check` clean on 37 functions, migration applied twice with functional + role assertions, governance `RELEASE APPROVED` |
| Compatibility | **unproven** | built to the documented contract; no real GoTrue delivery observed |
| Integration | **unproven** | function not deployed; no request from GoTrue has reached it |
| Real inbox end-to-end | **unproven** | no email received, no link clicked, no session established |

## 8. Closeout recommendation

Do **not** merge PR #975 as one unit.

1. Split the dependency/gate cleanup into its own PR — it is independently
   verified, reduces real risk, and is unrelated to auth.
2. Split the docs and bundle-guard work into a second PR, with the `WORKERS_CI`
   assumption resolved or explicitly recorded as an open risk.
3. Keep the auth receiver open, unmerged, until the three integration proofs are
   recorded. It is implementation-complete and production-unproven.
4. Apply the migration, deploy the function, set the secret and repoint the hook
   only as one approved change, with the §5 checks completed first.
