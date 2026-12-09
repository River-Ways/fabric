# Avenize Global Engineering Benchmark — Increment 1

Status: **in progress.** This is increment 1 of a multi-increment programme, not
a finished assessment. It records what was actually verified, one implemented
and negative-controlled fix, and the next concrete milestone.

Branch: `standard/global-engineering-benchmark`
Base: `3955aa89ca6dda4392562e5df303b057b8efff94` (the Ads Gate candidate — unchanged)
`main`: `f058729da6e6ea8b010dc10d445b887e123dc591` (untouched)

## 1. Method

The directive forbids manufacturing deficiencies. So each area was checked
against **what the repository actually contains** before any gap was recorded.
Where the repo already has strong infrastructure, that is stated as a strength,
not recast as a gap.

The single most productive lens was the repository's own doctrine —
**"a gate that does not run is not a gate"** — because it targets the class where
a control *looks* present while enforcing nothing.

## 2. Baseline (measured, this session)

| Signal | Value | Command |
|---|---|---|
| Local CI matrix (before change) | 62 PASS / 0 FAIL / 0 BLOCKED | `scripts/verify-local-ci.sh --all` |
| Unit test files | 134 (`tests/frontend`) | `find` |
| Security suites | 7 (`tests/security`) | `find` |
| Database suites | 52 (`tests/database`) | `find` |
| Migrations | 468 | `ls supabase/migrations/*.sql` |
| CI workflows | 39 | `ls .github/workflows` |
| Security scripts in `scripts/security/` | 21 | `ls` |

## 3. Maturity assessment by area (honest)

Levels: L1 functional · L2 reliable · L3 secure · L4 independently challenged ·
L5 release certified (human approval required — not awardable by AI).

| # | Area | Observed state | Level | Basis |
|---|---|---|---|---|
| 1 | Architecture / modularity | 157 pages, 92 components, 177 lib modules; conventions documented in `AVENIZE_ENGINEERING_CONSTITUTION.md` | L2 | working structure; no measured module-boundary analysis yet |
| 2 | Security / tenant isolation | RLS + SECURITY DEFINER closures + 7 security suites + `check_closure_function_guards.py` | **L3 (partial)** | many paths proven; **89 client-callable SECURITY DEFINER functions flagged unguarded by a static scan — not yet runtime-triaged** |
| 3 | Database integrity / migrations | 468 migrations, convergence planner, drift checks, closure guards | L3 | strong tooling; live apply is owner-gated |
| 4 | Testing (unit/integration/negative) | 134 unit files, negative controls in convergence + closure guards | L3 | negative-control discipline exists and is enforced |
| 5 | Performance / scalability | `tests/performance/`, bundle analysis, Lighthouse workflow | L2 | no measured scalability evidence in this increment |
| 6 | Workflow reliability / idempotency | `automation_runs` retry + dead-letter, event-bus dedup guard | L2 | infrastructure exists; not adversarially tested here |
| 7 | Observability / alerting | `platform_error_events`, `platform_ops`, incident-response + DR docs | L2–L3 | documented and wired; live config owner-gated |
| 8 | Developer experience | 39 workflows, `verify-local-ci.sh` zero-cost route | L3 | strong; CI runner outage is account-level (documented) |
| 9 | Deployment / resilience | Cloudflare worker config, deploy-env preflight, DR runbook | L2 | production promotion owner-gated |
| 10 | Documentation / governance / evidence | constitution hierarchy, governance registry, evidence contract in AGENTS.md | L3 | extensive; **a generated evidence artifact was stale (see 4.2)** |

**Weakest critical area governs the release claim: area 2 (security).**

## 4. Findings

### 4.1 FIXED + negative-controlled — dead security gate (P2)

`scripts/security/recommendation-rpc-contract.mjs` was committed but **never
invoked by any enforced path**. It:

- read the **superseded** `088_recommendation_outcome_loop.sql`; the four RPCs it
  targets are re-defined with `assert_business_access` guards in
  `zzzz...redteam_resource_ownership_closure.sql`;
- produced a **false** `REQUIRES_HARDENING` verdict;
- had **double-escaped regexes** (`\\.` in a regex literal matches a literal
  backslash, so it can never match `auth.uid()`);
- always exited **0**, so even if wired it would not have failed a build.

Zero unique coverage: `check_closure_function_guards.py` already pins and
verifies the same four RPCs (lines 70–73), with negative controls in
`test_convergence_guards.sh`.

**Correction:** deleted the script; added `scripts/check_security_gate_wiring.mjs`
(every `scripts/security/` file must be WIRED or HELPER; an ORPHAN fails the
build); wired into `security:all` and `verify-local-ci.sh`; added
`tests/security/security-gate-wiring.test.ts`.

**Evidence:**

| Item | Value |
|---|---|
| Commit | `038767197c61f9baf8674bb74157aafeb90dad25` |
| Tree | `6e6898506aec2d4e450e163a70f0fa319dcba0ed` |
| Checker result | 19 wired / 1 helper / 0 orphans |
| Negative control 1 | planted orphan → exit 1 |
| Negative control 2 | original orphan restored → exit 1 (names it) |
| Negative control 3 | removed → exit 0 |
| New test | `tests/security/security-gate-wiring.test.ts` 5/5 |
| Full matrix | **63 PASS / 0 FAIL / 0 BLOCKED** (was 62) |

### 4.2 OPEN — stale generated evidence artifact (P2)

`supabase/security/SECURITY_DEFINER_INVENTORY.md` (header says "generated —
scripts/security_inventory.py") is **stale**: it reports 417 functions scanned /
271 SECURITY DEFINER, while the generator now produces **858 / 319**. A
generated artifact that claims to be current but is not is exactly the "looks
like evidence" failure the directive targets. The generator is deterministic
(two runs identical — verified), so the artifact can be regenerated safely.

Status: **recorded, not fixed in this increment** (it would add 900 lines of
generated churn to a focused security commit). Recommended: regenerate and
commit as its own change, and add a determinism gate so it cannot drift again.

### 4.3 OPEN — unguarded client-callable SECURITY DEFINER functions (P0-candidate, needs triage)

A static scan (`scripts/security_inventory.py`) reports **32 `BIZID_UNGUARDED`**
functions; a stricter "final definition + client-callable" scan reports **89**.
**Neither number is a finding list.** The scan demonstrably produces false
positives — it flags `acknowledge_recommendation`, which we proved *is* guarded
in the closure. Many of the 89 are by design: public token endpoints
(`get_quote_by_token`, `respond_to_quote`, `get_invite_info`), triggers
(`audit_row_change`), and cron-only functions.

**This is the highest-priority open item** because it is the class that matters
most (area 2). It must be resolved by **runtime triage**, not static reading:
for each candidate, determine whether `anon`/`authenticated` can actually
execute it *and* whether a cross-tenant call succeeds. That is the next
increment's work.

### 4.4 Environmental — GitHub Actions runner outage (owner action)

All workflow jobs fail before runner allocation (`runner_id: 0`, `steps: 0`).
Account-level (documented in `docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_*`), not
a code signal. Local evidence is the substitute until the owner confirms the
Actions spending limit.

## 5. What was NOT done in this increment

Stated plainly rather than implied:

- No benchmark-repository source study (Cal.com / Supabase / PostHog / Temporal
  / Kubernetes) was performed in this increment. The findings above came from
  Avenize's own doctrine and tooling. Benchmark comparison is pending.
- Areas 1, 5, 6, 7, 9 were assessed by inventory and documentation, not by
  measurement. Their levels are provisional.
- No adversarial reviewer was engaged (no reachable agent-server; owner-gated).

## 6. Next concrete milestone

**Runtime-triage the client-callable SECURITY DEFINER set (finding 4.3).**
Build a check that, for each candidate function, records (a) whether anon /
authenticated hold EXECUTE and (b) whether a cross-tenant invocation is denied,
with a negative control. Fix any confirmed hole; record the rest as
by-design with the reason. This is area-2 work, the weakest critical area.

_This document was created by an AI agent (OpenHands) on behalf of the repository owner._
