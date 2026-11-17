# Ads Gate security closeout — anonymous cross-tenant invite acceptance

Candidate under review: `closeout/ads-gate-execution-20261109` @
`3955aa89ca6dda4392562e5df303b057b8efff94` (tree `4863167`).
Fix branch: `fix/ads-gate-anon-invite-tenant-closure` (current head is tracked by PR #697).
Earlier checkpoint: `4393d3760f1c06411deb2ca50d84492df3317595` (tree `fc7e5d1`).

**Evidence provenance:** the PR author reports reproducing the findings against the candidate's own migration chain on fresh `postgres:15` (468/468 migrations applied) with real role switches (`SET LOCAL ROLE` + `request.jwt.claims`). This automation has not independently rerun those database tests; treat the replay and test results below as **author-reported, not independently verified**. Nothing was applied to production, deployed, merged, or charged.

## Evidence rows

| # | Requirement | Affected components | Attack / test scenario | Exact command | Environment | Result | Artifact |
|---|---|---|---|---|---|---|---|
| F1 | Tenant isolation / authorization — unauthenticated access | `accept_invite(text,uuid,text,text,text)` (`001_initial_schema.sql`) | anon holds a `PUBLIC` grant on a `SECURITY DEFINER` function with no caller check; a pending invite token yields a staff row in that tenant at that invite's role (observed `owner`) | `tests/database/50_ads_gate_accept_invite_tenant_closure.sql` | postgres:15, fresh chain 468/468 | **FAIL pre-fix / PASS post-fix** | PR #697 |
| F1b | Tenant isolation — account takeover | same function; `auth.users` upsert | `ON CONFLICT (email) DO UPDATE SET encrypted_password` with an unchecked `p_email` overwrites any account's password (`ORIGINAL` → `ATTACKER-CHOSEN-PW`) | same | same | **FAIL pre-fix / PASS post-fix** | PR #697 |
| F2 | Tenant isolation — read | `invites` SELECT policy (`001_initial_schema.sql:189`) | policy ends in `OR TRUE`; a member of another tenant reads every live invite token | same | same | **FAIL pre-fix / PASS post-fix** | PR #697 |
| F3 | Authorization — fail-open predicate | `is_business_member(uuid)` | a **roleless** claim set (`{}`) satisfies "no sub AND role not anon/authenticated"; `assert_business_access(<victim>)` passes while a real foreign member is denied | same | same | **FAIL pre-fix / PASS post-fix** | PR #697 |
| — | Negative control | the regression suite itself | suite must fail against the vulnerable posture | `psql -f tests/database/50_…sql` on the unfixed candidate → **exit 3** | postgres:15 | **PASS (control holds)** | PR #697 |
| — | No over-restriction | legitimate invite flow | an invited user redeems their own invite via the canonical 2-arg form and joins with the invited role | same suite, "control" block | postgres:15 | **PASS** | PR #697 |
| — | Migration hygiene | new migration | full chain applies clean; the file is idempotent on re-apply | `scripts/check_migration_apply.py` | postgres:15 | **469/469 clean; idempotent** | PR #697 |
| — | No regression | existing suites | RLS attack, tenant RPC authorization, multi-user journeys, resource ownership | `tests/database/{04,32,41,46}_*.sql` | postgres:15 | **PASS** | PR #697 |
| — | Build / unit | frontend | typecheck, unit, security gates, governance | `npx tsc -b --noEmit`; `npx vitest run`; `npm run security:all`; `avenize_governance.py` | local | **0 / 1378 / PASS / RELEASE APPROVED (P0=0)** | PR #697 |

## Why the regression suite is trustworthy

The first requirement of a closure test is that it **fails against the defect
it exists for**. `tests/database/50_ads_gate_accept_invite_tenant_closure.sql`
was run against a pristine build of the candidate (a second database, the same
468 migrations, no fix applied) and failed with `TEST FAIL: F1: the
anon-executable accept_invite(text,uuid,text,text,text) overload is dropped`
(exit 3). On the fixed chain it passes. A suite that passed in both postures
would prove nothing.

## Fix summary (one migration, sorts last)

`supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_ads_gate_anon_invite_tenant_closure.sql`

- **F1** — drop both dead overloads (`(text,uuid,text,text,text)` and
  `(text,text,uuid)`); keep the canonical **2-arg** form (`src/pages/Join.tsx`)
  for `authenticated` only, revoking `anon`/`PUBLIC`. It already verifies the
  invited email against `auth.uid()`.
- **F2** — replace the policy with a tenant- and role-scoped predicate limited
  to `owner`, `admin`, and `manager`. Ordinary staff cannot enumerate invite
  tokens, including within their own tenant. The join page's token lookup goes
  through the `SECURITY DEFINER` `get_invite_info` / `validate_invite_token`,
  which are unaffected.
- **F3** — re-declare `is_business_member` fail-closed: `sub` present →
  membership only; claims never set → server-side (allow); explicit
  non-client role → allow; **claims set but roleless → DENY**.

Enforcement: the suite is registered in `.github/workflows/ci.yml` and
`scripts/verify-local-ci.sh`, so the closure is gated, not merely asserted.

## Remaining release blockers (owner actions — none closable from the codebase)

1. **Independent review of the fix SHA.** The directive requires independent
   review of the *final* SHA after fixes. `4393d376…` / tree `fc7e5d12…` is
   the SHA to review. The prior review of the earlier branch does not carry
   over.
2. **Merge + deploy decision.** Not made here. No production migration,
   deployment, DNS, billing, or live payment action was taken.
3. **CI runner allocation is broken (account-level).** Every workflow job
   fails **before runner allocation**: `runner_id: 0`, `runner_name: ""`,
   `steps: 0` (re-confirmed on run `42789528673`, 2026-11-10T09:17:57Z). This
   is upstream of workflow content and is not a code signal. Owner action:
   Settings → Billing → confirm the Actions spending limit/quota (GitHub Free
   with a $0 limit cannot allocate after the included minutes are exhausted).
   The local matrix (`scripts/verify-local-ci.sh`) is the evidence substitute
   until then.
4. **Signed commits / branch protection.** The token cannot read or write
   branch protection (`403 Resource not accessible by integration`), so
   required-signature enforcement cannot be verified or enabled from here.
   Owner action: repository Settings → Branches → require signed commits on
   `main`; enable commit signing for the pushing identity.
5. **Live database convergence.** The candidate's own `verify-production`
   path remains credential-gated (`SUPABASE_DB_URL`). Unchanged by this work.

## Verdict

**Ads Gate: NO-GO.** The candidate carried a **CRITICAL** unauthenticated
cross-tenant takeover (F1) plus two HIGH authorization defects (F2, F3); they
are fixed on `fix/ads-gate-anon-invite-tenant-closure` with a negative-tested
regression suite, but the gate stays closed until the fix is independently
reviewed, merged, and deployed, and until the account-level CI runner
condition is resolved by the owner.
