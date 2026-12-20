# Recovery sequence — integration, authentication, email hook

Companion to `SCHEMA_RECONCILIATION_2026-12-20.md`. Prepared for Issue #974.
Nothing here has been executed against production. Every step names the evidence
that closes it and the person or permission it needs.

---

## 0. The four states

A change is in exactly one of these states. Reporting must say which.

| State | Meaning | Evidence required |
|---|---|---|
| **In a PR** | Code and tests exist on a branch | PR number, head SHA, test run |
| **Integrated** | Present on `main` | merge commit on `main` |
| **Verified** | Required checks pass **on `main`** | check results against the `main` head |
| **Production-ready** | Correct behaviour proven against production | a real customer-path run against the deployed build |

A passing PR is not a passing `main`. A green build is not a working journey.

### Current position

| Item | State | Evidence |
|---|---|---|
| Auth failure copy | **In a PR** (#986, `d4d69d3`) | typecheck 0, unit 1390/1390, build 0 |
| Entitlement fail-closed | **Production** | live probe: unknown→false, discovery→false, crm→true, finance→false |
| Entitlement reproducible from repo | **Not achieved** | 124 functions differ; see schema reconciliation |
| Publish guard (#980) | **In a PR** | negative + positive run against the real artifact |
| Dead-UI fix for `AttendanceQuickAction` | **In a PR** (#985) | `check_silent_catch.mjs --components` fails on `main` |
| Generated artifacts | **Not integrated** | `contract-manifest` and `governance` fail on `main` |
| `auth-email-hook` | **Not deployed** | unsigned probe returns 404 |
| Customer One journey | **Not run** | needs a configured build (blocked, below) |

---

## 1. Dependency-aware integration order

Gates on `main` fail for reasons that other PRs already fix. Merging in this
order lets each gate go green on `main` rather than only on a branch.

1. **#986** — auth failure copy. No migration, no generated artifact. Cannot
   conflict with the others.
2. **Whichever of #975 / #985 regenerates `contract/manifest` and
   `governance/` registries** — this is the single change that turns
   `contract-manifest` and `governance` green. Pick one; committing the same
   regeneration in two PRs creates conflicts for no benefit.
3. **The dead-UI fix** (`AttendanceQuickAction.saveTimerSettings`) — carried by
   #985/#960/#867/#934. After this, `dead-ui` passes on `main`.
4. **Brand Constitution** — `index.html` must carry "The Avenue for Business".
   This is a one-line dependency that currently blocks the brand gate.
5. Re-run the full gate set **against the resulting `main` head**, not against
   the individual PR heads.

Do not merge #975 for the email hook. It carries the hook receiver, but the
receiver cannot be deployed or repointed yet (§3).

---

## 2. Authentication restoration (assignment D)

The blocker is configuration, not code. The application currently builds without
`VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY`, so it falls back to
`placeholder.supabase.co` and no sign-in can succeed.

### Owner decision required first

**Which Supabase project is production?** The session used `kgsgqvatyleetyquffya`
(PostgreSQL 17.6, pooler `aws-0-eu-north-1`). That is the project the existing
`SUPABASE_DB_URL` points at, but it is not proof of intent. **Do not guess it.**
Confirm the project reference and its publishable key before anything is set.

### Checklist

| # | Step | Evidence that closes it |
|---|---|---|
| 1 | Owner confirms the production project reference | written confirmation in #974 |
| 2 | Owner confirms the publishable key belongs to that project | key prefix + project settings screenshot |
| 3 | Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` on the **publishing** build environment | build log showing both present at build time |
| 4 | Rebuild; the publish guard must pass, not skip | `Publish gate: artifact is configured and publishable` |
| 5 | Inspect the deployed bundle: correct host present, key **not** printed to any log | `grep` of the served bundle for the host; key never echoed |
| 6 | Sign up with a real address; confirm the verification email arrives | message id from the provider, not a UI claim |
| 7 | Sign in; reach the workspace | the authenticated route renders, not a redirect loop |
| 8 | Password recovery end to end | reset link works once and expires |
| 9 | Authenticated navigation across the entitled modules | module gate returns the expected allow/deny |

Steps 6–8 depend on §3. Until the hook is correct, signup may create the user but
never deliver the confirmation mail.

### What must not be done

- Do not enable a build with a guessed project.
- Do not weaken the publish guard to make a build pass.
- Do not treat "the build succeeded" as "authentication works".

---

## 3. Auth email hook release gate (assignment E)

`auth-email-hook` returns **404** — it is not deployed. No deployed function
returns 403 to an unsigned request, so the reported hook 403 does not originate
in this repository; the configured URI is stale or external.

### The six compatibility checks

None of these can be closed from this environment: they need
`SUPABASE_ACCESS_TOKEN`, the project's auth configuration, and a real inbox.

1. **Deployment** — the function exists and answers its own 401 to an unsigned
   POST (proving it reached its verification gate, not a router 404).
2. **Signature scheme** — GoTrue signs with the standard-webhooks scheme; the
   receiver must verify the same `v1` signature over the raw body with the shared
   secret, and must reject a tampered body.
3. **Payload shape** — the receiver must parse the fields GoTrue actually sends
   (`user`, `email_data.token`, `email_data.redirect_to`, `email_data.email_action_type`),
   not a presumed schema.
4. **Delivery** — the canonical outbound path (`email-service`) must accept the
   rendered message and return a provider message id.
5. **Idempotency and retry** — a duplicate hook delivery must not send twice; a
   transient provider failure must not lose the mail.
6. **Rollback** — the current hook URI and secret must be recorded *before*
   repointing, so the previous state can be restored in one step.

### Order

Record current configuration → deploy the receiver → verify checks 1–3 with a
signed test payload → verify 4–5 with a real address → only then repoint → run
the journey → keep the recorded configuration until the journey passes twice.

Until all six are closed, #975 stays isolated: a receiver that is implemented and
tested is not evidence that the production hook works.

---

## 4. Reporting contract

Every workstream reports: what was inspected, what changed, what was
independently verified, what remains unverified, which of the four states it is
in, and the exact blocker with the person or permission needed.

Nothing in this document authorises a merge, a deployment, a migration, a secret
change, a DNS change, a hook repoint or a payment-mode change.

---

## 5. Verification register (updated 2026-12-20)

Independent checks performed this session. Each names what was run, not what was
assumed.

| Item | Verification | Result |
|---|---|---|
| #985 entitlement migration | applied **twice** on disposable `postgres:15` (chain: `ci_shim` → `001` → `028` → `20260101000005` → `049`) | idempotent, both passes OK |
| #985 gate matrix | 11 measured cases (tier boundaries, unknown module, trial, readiness, batch, cross-tenant) | all as expected; the two fail-open cases now deny |
| #985 privileges | `has_function_privilege` on the three functions | `anon`=false, `authenticated`=true |
| #975 hook signature | read `_shared/authEmailHook.ts` | standardwebhooks `${id}.${timestamp}.${body}`, HMAC-SHA256, `whsec_` base64, timing-safe, 300 s window, multi-signature header |
| #975 raw body | read `_shared/authEmailHookHandler.ts` | `await req.text()` once, used for both verification and parse — correct |
| #975 idempotency | read claim/mark path | ledger claim RPC, graceful `unavailable` when unapplied, 10 s provider timeout |
| Brand Constitution | `python3 scripts/check_brand_constitution.py` | **PASS** (was FAIL); fixed in `9323c53` |
| Dead UI | `node scripts/check_silent_catch.mjs --components` | **FAIL on main**, fixed in #985 — my duplicate was reverted rather than shipped twice |
| Generated artifacts | compared open PRs' file lists | #985 and #975 both regenerate them; not duplicated |

### Why the dead-UI fix was reverted here

I wrote a fix for `AttendanceQuickAction.saveTimerSettings`, then found #985
already carries a functionally identical one. Shipping mine would have created a
conflict and two competing repairs for one defect. Reverted; #985 is the single
vehicle.

### What is still unverified

- Whole-chain compatibility of #985 (the `migration-test` CI job covers it; my
  rehearsal used a minimal chain and a hand-widened `plan` CHECK).
- Any production behaviour: nothing was deployed, applied or repointed.
- The Customer One journey — blocked on the owner decisions in §2.
