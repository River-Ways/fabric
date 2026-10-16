# Avenize Closure Ledger — 2026-10-16

Single authoritative view of what is finished, what remains, what is deployed,
and what still gates launch. States: DISCOVERED → IN PROGRESS → IMPLEMENTED →
TESTED → MERGED → DEPLOYED → PRODUCTION VERIFIED → CLOSED.

Basis: `main` = `577049a1` (PR #513 merged). The ledger was opened against
`1fd0818`; `577049a1` added accessible names to the 23 icon-only buttons that
CL-15 recorded. Deployment was re-verified: a calibrated build of `577049a1`
produces the live bundle (`index-CEYPXjZy.js` + `index-G6C2hxn7.css`) exactly,
so #513 IS live (CL-11/CL-17).

## Legend

- **Implemented** = present in the tree.
- **Passed** = a named check was executed and observed green (log path given).
- **Deployed** = observed on the live host.
- These are never conflated below.

## Closure table

| ID | Severity | Item | State | Evidence |
|----|----------|------|-------|----------|
| CL-01 | P1 | Staff offboarding scoped to the target business | CLOSED | PR #503 `63feb48`; `db:44` PASS; governance 100% |
| CL-02 | P1 | Guided, persona-aware signup entry (no forced owner-only flow) | CLOSED | PR #504 `31be58b`; `tests/ux/guided-signup-entry.spec.ts`; UX green both browsers |
| CL-03 | P1 | WCAG-AA regression introduced by entry choices (muted token 3.6:1) | CLOSED | Fixed in #504; `accessibility.spec.ts` PASS |
| CL-04 | P2 | MaxKB knowledge adapter, guarded + optional | CLOSED (code) / BLOCKED (deploy) | PR #505 `086afa6`; governance 9/9; edge fn not yet deployed |
| CL-05 | P1 | Single canonical CSS entrypoint (duplicate global stylesheet cascade risk) | CLOSED | PR #506 `1305685`; CSS output proven semantically identical |
| CL-06 | P2 | Global/regional finance adapter foundation, honest capability status | CLOSED | PR #507 `92af2dd`; planned-only registry; tests PASS |
| CL-07 | P2 | Public marketing shells: 33/36 static pages had no navigation | CLOSED | PR #500 `168e7d6`; normalizer byte-idempotent; artifact check 48/48 |
| CL-08 | P2 | Homepage + pricing calm-premium redesign, interactive relationship map | CLOSED | PR #501 `8c3e618`; `tests/ux/homepage-refinement.spec.ts`; axe clean |
| CL-09 | P2 | Operational-truth/global-perspective closure plan (GP-01..GP-12) | CLOSED (docs) | PR #502 `58838f5`; queue, not proof — see notes |
| CL-10 | P2 | Inclusive discovery: whole-business SEO/AEO, honest platform claims | CLOSED | PR #508 `1fd0818`; discovery contract PASS (50 URLs); artifact 48/48 |
| CL-11 | P1 | Confirm the intended commit is actually live via Cloudflare | CLOSED | Re-verified 2026-10-16: live `index-CEYPXjZy.js` + `index-G6C2hxn7.css` == a calibrated build of `main` @ `577049a1` (the earlier `index-C6N7v6Cb.js` == build of `1fd0818` records the previous deploy) |
| CL-12 | P1 | Production schema/RPC convergence | **BLOCKED** | See CL-12 below — needs `SUPABASE_DB_URL` |
| CL-13 | P1 | CI scheduled-quota burn (account-level runner outage) | CLOSED (mitigation) | PR #509 `feb7d39`; burn 4.1/day (~360 min/mo); reintroduction guard negative-tested |
| CL-17 | P1 | Is the merged `#513` actually live? | CLOSED (verified live) | A calibrated build of `main` (`577049a1`) produces the live hashes exactly (see CL-11) |
| CL-18 | P0 | Fail-open defects in the production apply/verify path | CLOSED (guards) | Fixed + negative-tested; see Phase 1 below |
| CL-19 | P1 | Shadowed-column generator can delete committed repair coverage | CLOSED (guard) | Generator now refuses (exit 1) without `--force-write`; ratchet guard stands |

## Phase 1 — fail-closed convergence guards (2026-10-16)

Three fail-open defects were root-caused and closed. Each is a case where the
production path could report success without having verified anything:

1. `apply_convergence_plan.sh` read the plan via process substitution, so a JSON
   parse failure produced an EMPTY set and the script printed "Nothing to apply"
   and exited 0. A crashed planner was indistinguishable from a converged
   database.
2. `verify_live_db.sh` had no exit code and printed `ok` for 500 responses,
   empty bodies and network errors. It also captured the HTTP code as
   `000000` (curl's own `000` plus an `|| echo 000` fallback), which matched no
   case and fell through to a false `ok`.
3. `verify-production.sh` printed `warn` for unconfirmable checks without
   letting that affect the exit code.

Now: the set comes from a strict validator with distinct nonzero exit codes for
unparseable / missing / malformed / duplicate / unapproved / hash-changed plans;
an empty set is accepted only when a live probe has independently proven
convergence; an unreachable database or missing credential is INCONCLUSIVE, not
a pass; and unconfirmable checks fail unless `--allow-unconfirmed` is explicit.

**Evidence (all observed, not asserted):**
- `scripts/test_convergence_guards.sh` → `guards passed: 17 | failed: 0`
- `scripts/test_verifier_negatives.sh` → `negative checks passed: 8 | failed: 0`
- `tests/frontend/lib/convergenceGuards.test.ts` → 12 passed
- `probe_convergence_state.py --selftest` → PASS
- `approve_convergence_plan.py --check` → `approval matches the current plan`

## Still open

### CL-12 — Production database convergence (P1, BLOCKED)

Live probe (`scripts/verify-production.sh`, evidence
`supabase/contract/verification_report.json`):

- Object contract: **533 ok / 8 missing / 1 signature drift / 10 unreachable**.
- Column contract: **16 drift, all `DEPLOYMENT_DRIFT`**, 0 schema defects.

All 8 missing objects and the 1 signature drift are **defined in committed
migrations** and are absent from production only because the chain has not been
applied:

- `comment_attachments` (table) — `20261008200000_shadowed_schema_column_repair.sql`
- `can_export_business_data`, `demand_funnel`, `my_security_events`,
  `reconcile_email_campaign`, `record_announcement_view`,
  `record_business_capture`, `staff_hr_sensitive` (functions)
- `save_meeting_decision` — **signature drift** (live 3-arg vs canonical 4-arg);
  closure migration `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql`
  is committed and resolves it.

Readiness: the reviewed, bounded set (13 migrations) applies cleanly and
recovers the drift on a production-shaped rehearsal database. The full chain
applies **465/465 cleanly** on a fresh `postgres:15`
(`.artifacts/local-ci/db-migrations.log`) — but the full chain must **not** be
replayed against production (it is hand-managed; see the runbook for the
measured conflict in `zzzaaa_demand_capture.sql`). No code change is required —
this is a deployment action.

**Exact blocker:** no `SUPABASE_DB_URL` in this environment.
**Smallest unblock (safe path, replaces the withdrawn
`apply_migrations_live.sh` instruction):**

```
python3 scripts/approve_convergence_plan.py --check   # confirm nothing drifted
pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump
SUPABASE_DB_URL=… BACKUP_CONFIRMED=yes scripts/apply_convergence_plan.sh
bash scripts/verify_live_db.sh
APP_URL=https://app.avenize.com bash scripts/verify-production.sh
```

The path is fail-closed: an unparseable, unapproved or hash-changed plan, a
missing credential, or a missing backup acknowledgement all stop before anything
is written. See `docs/operations/PRODUCTION_DB_CONVERGENCE_RUNBOOK.md`.

### CL-14 — MaxKB edge function not deployed (P2)

`maxkb-knowledge` is the only edge function in the live-missing list. It is
optional and returns 503 when unconfigured; there is no frontend consumer, so it
does not gate launch. Deploy via `scripts/deploy_edge_functions.sh` with a MaxKB
oracle configured, or leave disabled.

### CL-15 — PR #478 (P2, deferred, NOT merged)

`ui/cohesive-business-os-upgrade` is a 288-file branch on **unrelated history**
(2820 commits, no merge base with `main`). Its stated goals were largely
delivered by #500/#501/#506/#508 (public site token unification, shared shells,
single stylesheet entrypoint). One claim remains partially open and is real:

- **Icon-only buttons without an accessible name** — a scan of `src/**/*.tsx`
  finds ~70 files with icon-only `<button>` elements lacking `aria-label`/
  `aria-labelledby`. This is a genuine WCAG 2.2 AA (4.1.2) gap.

Now **partially closed by a bounded follow-up, not by merging #478**: PR #513
(`577049a1`, in `main`) added accessible names to 23 icon-only buttons and
installed `scripts/check_accessible_button_names.mjs` as a scanner. It is
verified live (CL-17). #478 itself remains unmerged — a 288-file rewrite on
unrelated history cannot be reconciled safely.

### CL-16 — Dependabot (#510, #464, #463)

Dependency bumps. Not release-critical; reconcile separately.

## Production verification performed (2026-10-16)

- Live bundle/CSS hash == local build of `main` → frontend DEPLOYED.
- Public routes live (all 200): `/`, `/pricing`, `/features/crm`,
  `/features/finance`, `/answers/what-is-avenize`,
  `/answers/who-is-avenize-for`, `/compare/avenize-vs-odoo`, `/security`,
  `/resources`. `/login`, `/signup` → 308 to `app.avenize.com` (intended).
- No Cloudflare managed challenge present (`server: cloudflare`, no
  `cf-mitigated`); the previously reported challenge blocker is resolved.
- `robots.txt` 200 and `sitemap.xml` 200 (49 locs). The live `robots.txt` is
  Cloudflare's managed content-signals policy prepended to the repo rules; the
  repo's Allow/Disallow rules and sitemap reference are present, so the crawler
  boundary is functionally correct. Operator may still disable the managed
  overlay if a byte-exact file is required.
- Payments/email/platform edge functions reachable (HTTP 200/204); the retired
  `subscription-checkout` returns an inert 410 tombstone.
- Cloudflare configuration verifier: 31/31 checks passing.

## Local verification performed

- `scripts/verify-local-ci.sh --all`: **57 PASS / 0 FAIL / 0 BLOCKED**.
- Migration chain: **465/465 applied cleanly** on fresh `postgres:15`.
- Cloudflare artifact check: **48/48** with real build inputs.
- Discovery contract: PASS (50 sitemap URLs).
- RLS/authorisation DB suites db:04–db:44 all PASS.

## Release status — GO (with 2 named external blockers)

Evidence supports the public surface, authentication entry, marketing
coherence, and the deployed frontend being correct and live.

**Advertising gate: GO with conditions.** No unresolved P0 exists. The two
blockers below do not affect the public marketing surface or sign-in, but the
DB-convergence blocker does prevent certifying the full commercial lifecycle
(journeys touching the 8 missing objects). Recommend completing CL-12 before
paid acquisition scaling.

## External blockers

| Blocker | Completed despite it | Smallest action | Risk if skipped |
|---|---|---|---|
| `SUPABASE_DB_URL` unavailable (CL-12) | Chain proven apply-ready 465/465; drift fully characterised | Provide the connection string and run `scripts/apply_migrations_live.sh` | 8 objects + 16 columns missing in prod; meeting-decision signature drift can make a named-arg call ambiguous |
| MaxKB oracle config (CL-14) | Adapter shipped, guarded, optional | Configure oracle + secrets, or leave disabled | None — optional, no consumer |
