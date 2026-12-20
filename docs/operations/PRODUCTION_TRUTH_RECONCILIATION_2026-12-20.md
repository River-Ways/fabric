# Production truth reconciliation — 2026-12-20

Read-only reconciliation for Issue #974. No branch was merged, no migration was
applied, no deployment was made, no production setting was changed.

Every claim below is a command result from this session. Where something could
not be measured, it is marked `NOT MEASURED` rather than inferred.

---

## 1. Work in flight

| Measure | Value | How |
|---|---|---|
| Open pull requests | **316** | GitHub search API `is:pr is:open` |
| Open issues | **52** | GitHub search API `is:issue is:open` |
| Launch-relevant PRs inspected | 13 | `#980 #985 #975 #976 #973 #969 #968 #957 #959 #963 #909 #936 #939` |
| Launch-relevant PRs based on current `main` | 13 of 13 | all report base `ee85366` |
| Launch-relevant PRs merged | **0** | all `state: open` |

The earlier figure of 306 open PRs was correct for its measurement time; it has
since grown to 316.

## 2. Production database — measured directly

Connected read-only to the production project (`kgsgqvatyleetyquffya`,
PostgreSQL 17.6) using `SUPABASE_DB_URL`. Only `SELECT` and read-only function
calls were issued.

### 2.1 The entitlement gate is live and fails closed

`public.can_access_module(uuid,text)` in production is the **fail-closed**
implementation: it rejects non-members (`42501`), denies unknown modules, honours
`module_status.ready`, and honours the trial window.

Probed as a real free-plan member (`plan = free`, `current_tier = 0`):

| Module | can_access | entitled | ready | min_tier |
|---|---|---|---|---|
| `totally_unknown_module` | **false** | false | false | — |
| `discovery` (tier 2) | **false** | false | true | 2 |
| `crm` (tier 0) | **true** | true | true | 0 |
| `finance` (tier 1) | **false** | false | true | 1 |

`list_accessible_modules` and `is_business_in_trial` are also the hardened
versions; `is_business_in_trial` requires `plan = 'free' AND trial_ends_at IS NOT
NULL AND trial_ends_at > now()`, so a null trial date cannot grant access.

**Conclusion: the entitlement vulnerability described in #985 is closed in
production.** #985's remaining value is reproducibility (see 2.2), not the fix
itself.

### 2.2 The fix is not reproducible from the repository ledger

| Fact | Value |
|---|---|
| Latest migration recorded in `supabase_migrations.schema_migrations` | `20261203110734` (2026-12-03) |
| Repository migrations newer than that | **46** |
| `20261219080000_entitlement_enforcement_truth_restoration.sql` (the entitlement fix) recorded? | **No** |
| `module_plan_tiers` rows live | 26 (tier spread 0/1/2/4) |

The entitlement fix was applied **out of band** — the objects exist, the ledger
does not record them. This is the discrepancy Issue #974 asked to reconcile:
changes reached production without a recorded migration entry. The author
recorded on the previous ledger rows is `akinsify00511@gmail.com`; the
out-of-band change carries no author record at all.

Consequences:

1. A staging or disaster-recovery environment rebuilt from this repository would
   **not** contain the fix. The repository chain's own `can_access_module`
   (`20260101000005_two_flag_module_gate.sql`) fails closed on unknown modules but
   has **no membership guard, no trial handling, and a 0–3 tier scale** where
   production uses 0–5. A staging rebuild would therefore behave differently from
   production — the Customer One journey could not be validated against it.
2. Applying the chain to production would attempt 46 migrations whose objects
   already exist, with unknown results.

**Owner decision required:** approve applying #985's migration (which is written
to be safe against the live state) so production becomes reproducible, or
authorise a ledger-only reconciliation of the 46 out-of-band migrations.

## 3. Authentication / email hook — measured against the deployed project

Probed every deployed edge function with an unsigned `POST {}`:

| Function | HTTP | Body |
|---|---|---|
| `auth-email-hook` (#975) | **404** | `Requested function was not found` — **not deployed** |
| `email-service` | 401 | `Unauthorized` |
| `subscription-management` | 401 | `Unauthorized` |
| `paystack-webhook` | 401 | `Invalid signature` (reached its own HMAC gate) |
| `resend-webhook` | 503 | `Not configured` |
| `maxkb-knowledge`, `send-email`, `send-email-notification` | 404 | not deployed |
| all other deployed functions | 401 | `UNAUTHORIZED_NO_AUTH_HEADER` |

**No deployed function returns 403 to an unsigned request.** The reported hook
403 therefore does not originate in any function in this repository, and
`auth-email-hook` is not deployed at all. The configured hook URI is either stale
or points outside the Supabase function surface.

`NOT MEASURED`: the hook URI and secret themselves — they are dashboard state and
no Cloudflare/Supabase management credential is present in this environment.

**Next action (owner):** follow `docs/operations/AUTH_RELEASE_PACKET.md` §5 —
deploy `auth-email-hook` with `--no-verify-jwt`, set `SEND_EMAIL_HOOK_SECRET`,
then repoint the hook. Record the previous URI first for rollback.

## 4. Publish guard (#980) — independently verified

The guard was extracted from the PR head and run against the **actual current
artifact** (`dist/` built in this session):

| Case | Environment | Result | Exit |
|---|---|---|---|
| Local build | none | `not a Cloudflare publishing build — skipped` | 0 |
| Unconfigured artifact | `PUBLISHING=1` | refuses; names both missing variables and the placeholder | 1 |
| Unconfigured artifact | `WORKERS_CI=1` | refuses identically | 1 |
| Configured artifact (fixture) | `PUBLISHING=1` | `artifact is configured and publishable` | 0 |

The guard is sound in both directions.

**Reconciliation note:** `cloudflare-production.yml` states "Cloudflare Workers
Builds (automatic Git-based production deploys) stays disabled by policy", but
the work register in #980 records `Workers Builds: avenize` **passing** on PRs
#968/#973 (publishing a placeholder bundle) and **failing** on #975 once the gate
existed. The repository comment is stale; Workers Builds is attached. The policy
comment and the platform state must be reconciled by the owner, because the
guard's enforcement depends on which build command Cloudflare runs.

## 5. Defect fixed in this session

**A first customer on a misconfigured deployment saw `Failed to fetch`.**

`Login.tsx` and `Signup.tsx` rendered the auth provider's message verbatim
(`setError(error.message)`). When the bundle carries no Supabase configuration —
which is the current production state — the client points at a host that does not
resolve, so every attempt fails at the transport layer and the customer is shown a
developer string that names no cause and offers no action. This is a dead end on
the single most important path, and it also misattributes a deployment fault to
the customer.

Fixed:

- `src/lib/authFailureMessage.ts` — pure helper. Unconfigured build names the
  deployment; transport failures become an actionable sentence; genuine
  credentials / unconfirmed / rate-limited / duplicate failures keep specific
  copy; an unrecognised but actionable provider message is preserved.
- `Login.tsx`, `Signup.tsx` route all auth failures through it and show a
  `role="status"` notice **before** the customer tries, when the build is
  unconfigured.
- `tests/frontend/lib/authFailureMessage.test.ts` — 13 tests, including
  structural guards that fail if either page returns to `setError(error.message)`.

Negative-tested: reverting the Login fix fails the guard (`1 failed | 12 passed`);
restoring passes.

## 6. Status board

| Item | Status | Evidence |
|---|---|---|
| Entitlement fail-closed (#985) | **VERIFIED in production** | §2.1 probe |
| Entitlement reproducible from repo | **BLOCKED** — 46 unrecorded migrations | §2.2 |
| Publish guard (#980) | **VERIFIED (local, negative + positive)** | §4 |
| Production bundle configured | **BLOCKED_EXTERNAL** — needs Cloudflare build variables | §4 |
| `auth-email-hook` deployed (#975) | **OPEN** — 404 in production | §3 |
| Hook 403 root cause | **BLOCKED_EXTERNAL** — dashboard state unreadable | §3 |
| Misleading auth error on unconfigured build | **FIXED** (this branch, unmerged) | §5 |
| Customer One end-to-end journey | **NOT RUN** — needs a configured build + staging | §2.2, §3 |

## 7. Owner decisions needed

1. **Cloudflare build variables** — set `VITE_SUPABASE_URL` and
   `VITE_SUPABASE_ANON_KEY` on the publishing environment, then republish. Until
   then production cannot authenticate anyone.
2. **Reproducibility** — approve applying #985's migration, or authorise a
   ledger reconciliation of the 46 out-of-band migrations. Without one of these
   there is no staging environment that behaves like production.
3. **Auth hook** — deploy `auth-email-hook` and repoint the hook per the release
   packet; record the current URI first.
4. **Policy drift** — confirm whether Workers Builds is intentionally enabled and
   which build command it runs (`npm run build` vs `npm run build:cloudflare`).
