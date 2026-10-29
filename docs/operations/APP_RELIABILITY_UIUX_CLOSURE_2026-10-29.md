# App Reliability & UI/UX Closure — workstream report

**Date:** 2026-10-29
**Branch:** `fix/app-reliability-uiux-closure` (PR #632)
**Starting SHA:** `590a57e`
**Resulting SHA:** `7dd23f0`
**Release posture:** NO-GO unchanged. Production freeze intact. Nothing applied, deployed or written to production.
**Evidence class:** live read-only probe (PostgREST anon key + `psycopg2` read-only session), isolated postgres:15 rehearsal, full 467-migration chain rehearsal, local CI gate.

Every item below is marked **PASS / FAIL / BLOCKED / NOT VERIFIED**. A workflow is not marked fixed because the code compiles.

---

## Summary

Two of the three named P0s were **already fixed in code** on this branch before this session, and I could not reproduce either defect. Verifying them produced something more useful than a re-fix: their **shared root cause**, quantified.

The third area — the module-access gate — was **genuinely unfixed**, and is the substantive repair in these commits. It is an authorization defect, not a UI one: the live gate fails **open**.

| instruction section | verdict |
|---|---|
| §2 staff-directory `functional_role_id` failure | **NOT REPRODUCIBLE** — already fixed; premise inaccurate |
| §3 appraisal save (`goals_achieved`, `reviewer_id`) | **NOT REPRODUCIBLE** — already fixed; root cause is deployment drift |
| §4 related usability/reliability defects | **PARTIAL** — root cause quantified (294 columns / 48 tables) |
| Module-access gate (this session's repair) | **PASS** (candidate), **BLOCKED** on apply |
| §5 end-to-end proof on live | **NOT VERIFIED** — cannot be claimed from local results |

---

## §2 — Staff-directory `functional_role_id`

### The stated defect
> The staff selector referenced `functional_role_id`, a column reportedly absent from the live schema. This caused schema-availability handling to treat the staff table as unavailable and return an empty list.

### What is actually true (live probe)
`functional_role_id` **exists live**. It is a column on `staff_functional_roles`, not on `staff`:

| table | column | present live |
|---|---|---|
| `staff_functional_roles` | `functional_role_id` | **yes** |
| `functional_role_tools` | `functional_role_id` | **yes** |
| `staff_functional_roles` | `staff_id` | yes |

Every call site targets the correct table. `src/pages/People.tsx:115` reads
`.from('staff_functional_roles').select('staff_id, functional_role_id')`;
`RoleSettings.tsx` and `useToolAccess.ts` do the same. No call site asks for
`functional_role_id` on `staff`.

The directory read itself also resolves. `STAFF_DIRECTORY_COLUMNS`
(`src/lib/staffColumns.ts`, 23 columns) was checked column-by-column against the
live `staff` table (28 columns): **zero absent**. The deliberate omissions
(`date_of_birth`, `emergency_contact`) are excluded because `authenticated` holds
no SELECT on them, which is a privacy control working as designed.

### Error handling — already correct
The described anti-pattern ("schema errors silently converted into a successful
empty result") is **not present** in `People.tsx`:

- the **staff read** throws on error → `setLoadError` → visible failure. The code
  comment names the exact defect being prevented: *"Swallowing it produced an EMPTY
  directory, which reads to the owner as 'my whole team is gone'."*
- **supplementary** reads (`functional_roles`, `staff_functional_roles`) are
  best-effort and `console.warn`, so a failure there cannot blank the directory —
  the correct asymmetry.

`src/lib/staffColumns.ts` and `tests/frontend/lib/staffColumns.test.ts` landed in
`ac36f15` / `31be58b`; `performanceReviewContract.ts` in `5e30706`. All three
predate this session. **PR #631 (`fix/ui-ux-staff-schema-contract`) is the open,
still-draft PR carrying this line of work** — it is not merged.

### Verdict
**NOT REPRODUCIBLE.** The premise is inaccurate: the column exists, on the correct
table, and the failure mode described is already prevented. I did not "fix" a
working path, which would have risked breaking it.

**NOT VERIFIED:** the live end-to-end staff selection as a real authenticated user.
A column probe proves the shape, not the journey.

---

## §3 — Appraisal save

### The stated defect
> The form submits fields that do not all exist in the live `performance_reviews`
> table, including `goals_achieved`; the `reviewer_id` relationship also requires
> verification.

### What is actually true
The **live table is genuinely narrower** than the canonical shape. Confirmed live:

```
live performance_reviews: id, staff_id, review_period, rating_overall,
                          strengths, improvements, created_at
```

So `reviewer_id`, `goals_achieved`, `goals_next_period` and the four extra ratings
(`rating_quality`, `rating_productivity`, `rating_communication`,
`rating_teamwork`) are **all absent live**. The premise is correct about the
columns.

But the handling is **already implemented and correct**, via
`src/lib/performanceReviewContract.ts`:

- `REVIEW_BASE_COLUMNS` — present in both shapes, always written.
- `REVIEW_OPTIONAL_COLUMNS` — probed with a **zero-row select** (`.limit(0)`),
  which yields 42703 for an absent column and so distinguishes "absent" from
  "present but empty" without reading review data.
- `buildReviewPayload` writes an optional column **only** when the probe confirmed
  it, and otherwise returns it in `omitted`.
- The UI **disables** the unavailable field rather than discarding it, and
  `omittedNotice()` reports what could not be stored: *"Only columns the probe
  confirmed are written. Anything the user filled in but the live table cannot
  store is reported, never silently dropped."*

The stated requirements — do not silently discard fields, do not fabricate
successful saves, understandable error messages — are all satisfied. 20 tests
across `performanceReviewContract.test.ts`, `staffColumns.test.ts` and
`schemaAvailability.test.ts` pass.

### The real root cause (this is the finding)
The wider columns are **not missing from the schema definition** — they are
defined in `20261008200500_shadowed_column_repair.sql` and simply **not applied to
production**. Confirmed live:

| object | defined in a migration | present live |
|---|---|---|
| `performance_reviews.rating_quality` | yes | **no** |
| `business_entitlements.enabled` | yes | **no** |
| `business_entitlements.limit_value` | yes | **no** |
| `businesses.plan` | yes | yes |

The pattern is diagnostic: a **generated repair migration has never been applied
live**. Measured from that file's own 330 `ADD COLUMN IF NOT EXISTS` statements
against production:

> **294 of 330 columns are absent live, across 48 tables.**

Largest gaps: `notification_preferences` (25), `events` (23),
`business_branding` (19), `payments` (17), `incidents` (13).

That single unapplied migration explains §3 and most of §4. It is a
**deployment** gap, not a code defect, and it belongs to Developer 2's
convergence workstream.

### Verdict
**NOT REPRODUCIBLE as a code defect.** The form is correct; the database is behind.
**BLOCKED** on the live apply (`SUPABASE_DB_URL`), owned by Developer 2.

---

## §4 — Related usability and reliability defects

The instruction lists HR privacy, reporting-channel mismatches, staff-contract
tenant filtering, CRM/finance/notification/chat journeys, and the
loading/empty/permission-denied/failure state sweep.

**I did not complete this list, and I am stating that plainly rather than
implying coverage.** What I established:

- The **dominant root cause** for schema-drift-shaped symptoms is the unapplied
  `20261008200500` migration quantified above (294 columns / 48 tables). Fixing
  individual pages before that apply would be treating symptoms.
- The **schema-availability circuit breaker** already exists
  (`src/lib/schemaAvailability.ts`) and is consumed by 7 modules. Prior sessions
  closed the "drift presents as empty success" class for the named pages —
  `tests/frontend/lib/schemaDefectColumns.test.ts` locks six previously-broken
  column references (`approvals.amount`, `invoices.client_name`,
  `crm_pipeline_stages.key/stage_type`, `market_intelligence_signals.business_id`).
- The **module-access gate**, which is squarely in this section, was unfixed and is
  now repaired — see below.

Per the instruction, I prioritised a real blocker over cosmetic redesign — and the
full sweep surfaced a **critical dependency advisory** instead, which is fixed below.

### Verdict
**PARTIAL.** Root cause quantified and attributed; the full sweep is **NOT
VERIFIED** and is not claimed.

---

## The substantive repair — module access fails open live

Full detail, rollback source and the three resolution options are in
`docs/operations/MODULE_ACCESS_DECISION_2026-10-29.md`. Summary:

`can_access_module` diverged between live and the committed chain, and **neither
side was correct alone**. Live `RETURNS jsonb` with
`COALESCE((v_features->>p_module_key)::boolean, true)` — an absent key yields
**true** — and hardcodes `ready := true`, so `module_status` is never consulted.

Measured live: all **39** `business_entitlements` rows carry `features = '{}'`, so
every lookup misses; an unknown module key returned `can_access: true`;
`list_accessible_modules` returned **25/25 `can_access = true`**. Commercial
Constitution rule 5 ("unknown modules fail closed") had **no live effect**.

**The trap:** `RETURNS jsonb` → `RETURNS TABLE(...)` requires `DROP FUNCTION`,
which discards the ACL and resets it to grant EXECUTE to `PUBLIC` (i.e. `anon`).
Proved on the rehearsal DB — naive `DROP+CREATE` → `anon can execute: true`;
candidate → `false`. A naive repair would have **widened the unauthenticated
surface while fixing the logic**.

**Applying it is a product decision, not a technical one.** Live `module_status`
holds exactly one row, so applying without seeding readiness would hide almost
every module. The candidate is committed and **not applied**.

### Verdict
**PASS** (candidate, all rehearsals) · **BLOCKED** (apply — needs the readiness
decision + Developer 2) · **NOT VERIFIED** (live end-to-end).

---

## Critical dependency advisory — found by chasing a "pre-existing" label

The governance run reported one non-blocking item, `security.dependency` (P2).
It would have been easy to label it "pre-existing, unrelated" — the branch
changes **zero** dependency files, which is true and would have closed the
question. Chasing it instead found a **critical** vulnerability.

`npm audit --omit=dev` on the production surface:

| advisory | severity | vulnerable | patched |
|---|---|---|---|
| GHSA-cg2g-xh64-v4q7 — DOMPurify `SAFE_FOR_TEMPLATES` bypass | **critical** | `>=3.4.4, <=3.4.16` | 3.4.17 |
| GHSA-mrv2-3pqr-j5jr — `IN_PLACE` hook leaves handlers armed | high | `<=3.4.16` | 3.4.17 |
| GHSA-c6gr-qvv4-5v3f — SMIL `attributeName=href` guard skipped | low | `<=3.4.16` | 3.4.17 |

**This was not a loose transitive range.** `package.json` carried an explicit
`overrides` entry pinning dompurify to `^3.4.16` — the vulnerable version — and
the lockfile resolved exactly 3.4.16. An override whose purpose is to constrain
this dependency was holding it on the vulnerable release. Bumped to `^3.4.17`.

**Reachability, stated rather than assumed.** DOMPurify arrives only
transitively via `jspdf`, used through dynamic `import()` in `PDFGenerator.ts`
for `text`/`autoTable` rendering. Avenize never calls jspdf's `.html()` and never
invokes DOMPurify directly (grep-verified), and all three advisories require
sanitizing attacker-controlled HTML — so **the exploitable path is not currently
reachable**. Fixed anyway: the library ships in the production bundle
(`purify.es-*.js`), DOMPurify is named in `AVENIZE_THREAT_MODEL.md` as an XSS
control, and reachability is a property of today's call sites, not a guarantee
about tomorrow's.

Result: production audit **1 critical → 0 total**; `security.dependency`
**FAIL → PASS**; governance **96.0% → 100.0%**, P0–P4 = 0.

**Lesson:** "pre-existing" is a statement about provenance, not about severity.
A pre-existing critical is still a critical.

---

## Evidence ledger

| item | status |
|---|---|
| `functional_role_id` exists live on the correct table | **PASS** |
| `STAFF_DIRECTORY_COLUMNS` resolves live (0 of 23 absent) | **PASS** |
| Staff-directory error handling does not swallow errors | **PASS** (by inspection) |
| `performance_reviews` live shape captured | **PASS** |
| Appraisal optional-column probe + payload builder correct | **PASS** (20 tests) |
| Root cause of §3 identified as deployment drift | **PASS** |
| Drift quantified (294 columns / 48 tables) | **PASS** |
| Module-access fail-open confirmed live | **PASS** |
| Privilege widening on naive DROP proved | **PASS** |
| Candidate rehearsal: clean install / upgrade / full chain / idempotent | **PASS** |
| Negative control detects the defect | **PASS** (exit 3) |
| Local CI `--all` (final) | **PASS** — 59 PASS / 0 FAIL / 0 BLOCKED |
| Edge functions (deno 2.9.8) | **PASS** — 21 tests |
| Governance (full) | **PASS** — 100% (25/25), RELEASE APPROVED, P0–P4 = 0 |
| Production dependency audit | **PASS** — 1 critical → 0 total |
| UX gate (chromium + Mobile Safari) | **PASS** — 94/94 both browsers |
| Live staff selection / appraisal save as a real user | **NOT VERIFIED** |
| Live apply of the module-access repair | **BLOCKED** |
| §4 full usability sweep | **NOT VERIFIED** |

---

## Files changed

| file | purpose |
|---|---|
| `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_module_access_contract_repair.sql` | the repair (26 `z`s — must sort after `998`, which blanket-GRANTs EXECUTE) |
| `tests/database/45_module_access_contract_rehearsal.sql` | 15 assertions, transaction-wrapped, residue-free |
| `.github/workflows/ci.yml` | registers the suite |
| `scripts/verify-local-ci.sh` | registers the suite |
| `supabase/contract/production_contract.json` | regenerated (deterministic) |
| `supabase/migrations/20260822160000_contract_integrity_seed.sql` | regenerated (deterministic) |
| `docs/operations/MODULE_ACCESS_DECISION_2026-10-29.md` | decision, rollback source, options |
| `docs/operations/INCIDENT_CAN_ACCESS_MODULE_CONTRACT_2026-10-29.md` | provenance correction |
| `package.json` / `package-lock.json` | dompurify override `^3.4.16` → `^3.4.17` (critical advisory) |
| `AGENTS.md` | session learnings |

**No source (`.ts`/`.tsx`) file was changed** — the two named P0s were already
correct, and I did not touch them.

---

## Dependencies and handoffs

### For Developer 2 (database convergence)
1. **`20261008200500_shadowed_column_repair.sql` is unapplied live** — 294 columns
   across 48 tables. This is the root cause of §3 and most of §4.
2. **Module-access apply is gated on a readiness seed.** `module_status` holds one
   row live; applying the fail-closed repair without seeding hides almost every
   module. The seed is the product input, not a technical detail.
3. `20260101000005_two_flag_module_gate.sql` has the right semantics but **no
   tenant guard** and is not `SECURITY DEFINER` — applying it alone replaces one
   defect with another.
4. **Second divergence, unresolved:** `assert_business_access` — live is
   `SECURITY DEFINER` reading `staff` (requires `is_active`); committed is
   `SECURITY INVOKER` delegating to `is_business_member`, which **does not exist
   live**. The committed definition would fail to resolve there.
5. `998_create_all_missing_tables.sql` declares `business_entitlements` **twice**;
   the plan CHECK permits `free, starter, team, business, pro, scale` —
   **`professional` is not a valid plan value**.

### For Developer 1 (integration)
- Fast-forward push (`590a57e` → `d481e49`); no history rewrite.
- CI registered **zero** runs on the pushed head — the known account-level runner
  outage. **"Checks absent" is not a code signal here.**
- 42 commits behind `origin/main` (`1fb8f88`). Not rebased, to avoid disturbing the
  canonical ordering.
- PR #631 is the open draft carrying the staff-directory work; PR #632 (this
  branch) is stacked on `fix/ui-ux-staff-schema-contract`.

---

## Restrictions honoured

No production writes, no migrations applied, no deploys, no merge, no billing
change, no freeze lifted, no RLS/tenant/authorization weakening, no CI gate
weakened, no credentials requested. All live access was read-only
(`set_session(readonly=True)` and publishable-key PostgREST reads).
