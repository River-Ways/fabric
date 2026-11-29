# Ads Gate — Developer 1 (Integration Lead) candidate handover

Date: 2026-10-26. Purpose: one coherent, reproducible release candidate for
independent certification by Developer 4. **No production write, migration
apply, deployment, merge, billing change, branch-protection change or freeze
removal was performed by this work order.**

---

## 1. Candidate

| Item | Value |
| --- | --- |
| Candidate branch | `integration/ads-gate-candidate-2026-10-26` (local; push attempted separately) |
| Merge commit | `e2aa079c821a74384ea99c34a2659c95a5ab3bb9` (parents: `f91e0bcc…` + `55ccd698…`) |
| Base SHA (`main`) | `19ab766caaa02ce6f5bd78696a328b428f47030e` |
| Merge base with `main` | `19ab766caaa02ce6f5bd78696a328b428f47030e` (candidate is a strict descendant) |
| Code-complete SHA | `3e18f91b86ecaf8232017203d07d73cb7f3c0ae1` (6 commits over base; this document is committed on top of it — the branch tip is the candidate to check out) |
| Chain size | 507 migration files (from `integrate`); reviewed apply set **38** |
| Working tree | clean |

Commits over base, in order:

| SHA | Subject | Origin |
| --- | --- | --- |
| `e2aa079c` | merge: integrate + reconcile | this work order |
| `65b9064d` | frontend column contract repair + final-state authorization check | this work order |
| `d110349c` | fix(build): dependency gate must not scan gitignored files | cherry-pick of `3e385056` (CL-21) |
| `56b2fc91` | fix(deps,governance): true failure severity + dompurify floor | cherry-pick of `5fc24978` (CL-20) |
| `d271bd8a` | test(governance): deterministic assistant unit suite | cherry-pick of `48557771` (CL-23) |
| `3e18f91b` | fix(convergence): renumber prerequisite → filename order = dependency order | this work order |

---

## 2. Branch / PR / commit reconciliation table

Verified with `ls-remote`, `merge-base`, `rev-list --left-right --count` and
`ls-tree` on this runner on 2026-10-26.

| Line | Full SHA | Pushed & fetchable? | Chain files | Approved set | Own gates measured here |
| --- | --- | --- | --- | --- | --- |
| `main` | `19ab766caaa02ce6f5bd78696a328b428f47030e` | yes (fetched) | 466 | 13 = plan 13 | validator rc=0, guards 29/0 |
| `integrate/pre-ads-authz-closeout` | `f91e0bccdd8d7fbe377651937d698b2b74be3005` | yes (fetched, 2026-10-24 15:28) | 507 | 32 = plan 32 | validator **rc=0**, guards **42/0** |
| `reconcile/final-candidate` | `55ccd6986620311f36cf232c0408712673b7ae63` | yes (fetched, 2026-10-24 20:45) | 495 | approved **34** vs plan **29** | validator **rc=5**, guards **31/1** |
| `freebuff/0c5c…9ba29` (this chat's line) | `48557771a15cadf89c4faf6023653e45c8b753e0` | local only (not a remote ref) | 466 | 13 | source of CL-19…CL-23 |
| `session-a/provisional-candidate-2026-10-26` | `f3d9062589c9bc905029f26b177174ef281dd816` | local only | 495 | — | ports of CL-20/CL-21 + governance test |
| `freebuff-base` | `4e8b74bf5f30d196a08133a369077c937e1e40bf` | local only | — | — | not part of the release line |

Reported commits that **cannot be verified because they are not reachable**:

| Reported SHA | Reported by | Status |
| --- | --- | --- |
| `9a29d9b2` on `cl12-consolidated-2026-10-26` | Session 8 (CL-58) | `could not find remote ref` on fetch; `cat-file -t` MISSING locally |
| `0ff325a2`, `55b37d50`, `4e796e91` on `reconcile/final-candidate` | Session 9 | not present in the fetched history of that branch (its tip is `55ccd698`, 2026-10-24) |
| `be3badd5` (read-only ACL probe) | Session 4 | MISSING |
| `64f2014a` | earlier cycle | present locally, not on any remote ref |

**PR inventory: BLOCKED (external dependency).** The repository is private:
unauthenticated `GET /repos/…/pulls` and `GET /repos/…` both return **404**,
`gh auth status` reports *not logged into any GitHub hosts*, and no `GH_`/
`GITHUB_` credential exists in the environment. `cloud_git` fetches named
branch refs but resolves PR refs as `refs/heads/…`
(`refs/pull/617/head` → `couldn't find remote ref refs/heads/refs/pull/617/head`).
Consequence: PR #617, #619, #620–#625, #627, #628, #630, #631 head SHAs,
mergeability, check runs and the self-hosted runner inventory **could not be
read**. Required: a least-privilege **read-only** `repo` credential through the
approved mechanism — never pasted into chat.

---

## 3. The five reported migration sets — provenance (Task 5)

These are **not interchangeable**; each answers a different question.

| Set | Value | Where it comes from | What it is for |
| --- | --- | --- | --- |
| **466-file baseline** | 466 | `main` @ `19ab766c`, `ls-tree supabase/migrations` | the committed chain on the integration base |
| **507-migration chain** | 507 | `integrate/pre-ads-authz-closeout` @ `f91e0bcc` | the same chain after Developer 2's CL-53/approval-chain/notification work (+41 files) |
| **495-migration chain** | 495 | `reconcile/final-candidate` @ `55ccd698` | Developer 3's line (+29 files: rehearsal shims, prerequisites, contract tooling) |
| **480 live-applied** | 480 of ~494 | live production probe, `PRODUCTION_RECONNAISSANCE_2026-10-22.md:23` | what the **live database** records as applied — production is a *partial, unrecorded* apply, and the reason a fresh full-chain replay is not a valid test of production |
| **13-migration reviewed set** | 13 | `main` `convergence_plan.approved.json` (plan 13 = approved 13) | the baseline approved package on `main` |
| **32-migration reviewed set** | 32 | `integrate` (plan 32 = approved 32) | Developer 2's approved package |
| **34-migration rehearsal set** | 34 approved vs **29** in plan | `reconcile` | Developer 3's rehearsal package — **internally inconsistent**, which is why its validator returns rc=5 |
| **23-migration runbook set** | 23 | `CONVERGENCE_APPLY_SET_2026-10-22.json` (2026-10-22) | historical; superseded; its generator-drift defect is CL-52 |
| **Candidate set (this handover)** | **38** | union of 32 and 34 (=37) + the frontend repair (+1) | see §4 |

Union arithmetic, verified: `|32 ∪ 34| = 37`, common = 29; only-in-integrate =
3 (`zzzb_security_audit_log_bootstrap`, `…_security_audit_integrity`,
`…_internal_caller_guard_restoration`); only-in-reconcile = 5
(`convergence_prerequisites` + the four `defining_migrations_added`).

---

## 4. Exact migration manifest, ordering and hashes (38)

Strict filename order — this chain encodes dependency order in the filename
(`plan_migration_convergence.py`: *"filename order IS dependency order"*).
Full sha256 values live in `supabase/contract/convergence_plan.approved.json`.

| # | migration | sha256 |
| --- | --- | --- |
| 1 | 20260824200000_meeting_lifecycle_compliance.sql | `54a361fa2847` |
| 2 | 20260914180000_convergence_prerequisites.sql | `b1f531867411` |
| 3 | 20260914190000_harden_mass_assignment_column_privileges.sql | `e8512d06ca63` |
| 4 | 20260914192000_harden_insert_system_fields_v1.sql | `b959ca09018b` |
| 5 | 20260921100000_pg_cron_platform_health_check.sql | `6786d1a7e328` |
| 6 | 20261008200000_shadowed_schema_column_repair.sql | `05014448ea79` |
| 7 | 20261008200500_shadowed_column_repair.sql | `56fc57c88f12` |
| 8 | 20261008213000_observer_exception_scan_schedule.sql | `e162decfb718` |
| 9 | 20261010100000_email_events_processing_claim.sql | `f07a1581a3a2` |
| 10 | 20261016120000_convergence_residual_column_repair.sql | `60606e9de6e1` |
| 11 | 20261020183000_harden_goods_receipt_integrity.sql | `e947345619f5` |
| 12 | 20261020190000_atomic_goods_receipt_rpc.sql | `e276a8981913` |
| 13 | 20261020213000_atomic_purchase_order_save.sql | `63542fc7c501` |
| 14 | 20261021001500_paystack_atomic_settlement.sql | `737245609157` |
| 15 | 20261021003500_paddle_atomic_settlement.sql | `c5400b998aa8` |
| 16 | 20261022090000_account_deletion_scheduler_auth_repair.sql | `9bcf264cb4be` |
| 17 | **20261025000000_frontend_contract_column_repair.sql** | `58878433af5c` |
| 18 | zzzaaa_demand_capture.sql | `cec133caa553` |
| 19 | zzzb_security_audit_log_bootstrap.sql | `bb27a664ae1d` |
| 20 | zzzc_my_security_events.sql | `a6d1378a79dc` |
| 21 | zzzzzz_capture_emitter.sql | `4a4344ee69e4` |
| 22 | zzzzzzz_live_schema_reconcile_docs_comments.sql | `2ec938a33893` |
| 23 | zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql | `f3b0fb29bbe1` |
| 24 | zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql | `5eb757dbda81` |
| 25 | zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql | `70bba3431f8b` |
| 26 | zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql | `30bca937bc86` |
| 27 | zzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql | `48f6903f1da6` |
| 28 | zzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql | `183ef10e5a5f` |
| 29 | zzzzzzzzzzzzzzzzzzzzzzzz_security_audit_integrity.sql | `9701bded034f` |
| 30 | zzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql | `23751ec06890` |
| 31 | zzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql | `4a5c7c88031e` |
| 32 | zzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql | `167e26360d76` |
| 33 | zzzzzzzzzzzzzzzzzzzzzzzz_payments_ledger_column_closure.sql | `63913fc5022f` |
| 34 | zzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql | `b3580b9abdf0` |
| 35 | zzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql | `e8fdcb113406` |
| 36 | zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql | `06b2627fdd7f` |
| 37 | zzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql | `32c91cc2e507` |
| 38 | zzzzzzzzzzzzzzzzzzzzzzzzzzzz_internal_caller_guard_restoration.sql | `c1207d22bf44` |

---

## 5. Conflict-resolution and cherry-pick record (Tasks 3–4)

### Merge (2 conflicts, resolved selectively)

| File | Conflict | Resolution |
| --- | --- | --- |
| `AGENTS.md` | both sides appended session notes | **both kept** — common prefix 6458 lines + our 1650 + their 784; no content discarded |
| `supabase/contract/convergence_plan.approved.json` | two regions | **union**: 32 ∪ 34 = 37 entries, `migration_sha256` recomputed from the merged tree, reconcile's `rehearsal`/`candidate`/`prerequisite_migration`/`defining_migrations_added` provenance retained, `summary.reviewed_apply_migrations` corrected to the real length. Later +1 = 38 (§6). |

No conflict touched `supabase/migrations/` policy files, RLS, workflows or
`src/`. Files changed on **both** sides since the merge base were only those two.

### Cherry-picks (each inspected before applying)

| Original | Subject | Result | Verification |
| --- | --- | --- | --- |
| `3e385056` CL-21 | dependency gate must not scan gitignored scratch files | clean → `d110349c` | clean run rc=0 (41 declared packages); **negative control**: `src/probe-cl21.ts` with `import 'pg'` → rc=1, file named in output, then rc=0 after removal |
| `5fc24978` CL-20 | true failure severity + dompurify floor | clean → `56b2fc91` (4 files) | `test_governance_engine.py` all assertions pass; dompurify `^3.4.17` in package.json **and** lock `3.4.17`; dependency gate rc=0 |
| `48557771` CL-23 | deterministic governance assistant unit suite | 1 conflict → `d271bd8a` | `CLOSURE_LEDGER` conflict resolved append-only (ours + theirs, nothing dropped); test file applied cleanly and runs in the green 191-file suite |
| `1f534b0a` CL-22 | storage dependencies in planner/validator/apply | **NOT ported — deferred** | it edits the plan generator, approver, validator and apply pre-flight; doing that here would require a *second* regeneration + re-approval cycle inside one work order. Its core concern is already covered on this line by the existing guard *"approved set creates security_audit_log before its readers"* (position 19 bootstrap before position 20 reader). **Owner decision.** |

Preserved by construction: tenant isolation, RLS, fail-closed authorization,
negative controls, security tests and required CI checks. The only ordering
change made is described in §6; **no test, guard, validator rule or required
check was relaxed**.

### Ordering defect found and fixed (Task 6/7 boundary)

Both source candidates place `…_tenant_rpc_authorization_closure.sql` (pos 26)
**before** `…_function_privilege_closure.sql` (pos 31), i.e. the closure's
assertion runs, then later grants move the database past it. See §7.

The merge initially pinned `20261024000000_convergence_prerequisites.sql`
first, which broke the required `convergencePlan` contract test
("reviewed set is dependency-ordered (sorted by filename)"). Evidence showed
the prerequisite genuinely must precede `20260914190000…:150`, whose
`GRANT INSERT (name, code, …) ON TABLE public.teams` is unguarded. Rather than
relax the required test, the sequence key was corrected to
`20260914180000_convergence_prerequisites.sql`, so filename order is again
dependency order in **both** a production-shaped target and a fresh chain.

---

## 6. Task 6 — planner accounting for every approved finding

`scripts/generate_frontend_contract_repair.py` (new) derives the repair from
the chain's own declarations, so it cannot disagree with the chain.

| Check | Result |
| --- | --- |
| measured gaps | **93** (`supabase/contract/frontend_column_gaps.json`, measured read-only against production) |
| repaired by the new migration | **90** — type + default taken verbatim from the declaring migration, each statement carries its source |
| excluded as owner decisions | **3** — `approval_requests.entity_type`, `approval_requests.rule_id`, `staff_contracts.business_id` (allowlist by name, not a filter) |
| undeclared-but-not-allowlisted | **0** — otherwise the generator exits 1 |
| registered in plan **and** approved set | yes (position 17 of 38) |
| reproducible | `--check` rc=0 |

New guards (`scripts/test_convergence_guards.sh`, 42 → **50**, 0 failed):
reproducible repair; gap coverage 90+3=93; repair present in both plan and
approved set; **negative control** — an undeclared gap outside the allowlist
is refused; **negative control** — a hand-edited repair fails `--check`.

Deliberately **not** emitted: `NOT NULL`, foreign keys and `CHECK` constraints
(additive nullable-add is the only always-safe form on a populated table);
the residual divergence is recorded in
`supabase/contract/frontend_repair_report.json`.

---

## 7. Task 7 — no later migration reopens privileges (effective-privilege evidence)

**Reported finding (Session 9):** position 24 grants `enforce_approval(…)` and
`run_business_health_audit(uuid)` to `authenticated` after the closure at
position 24, "neither of which carries a membership predicate" → 2 offenders.

**Verified here, and the conclusion is narrower than reported:**

* Both functions are defined **once**, in `zz_rpc_tenant_guards_closure.sql`,
  and both bodies open with the canonical Session-33 guard:
  `IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) …`.
* `get_current_staff()` is `SECURITY DEFINER` filtered on
  `s.user_id = auth.uid() AND active` → **no rows for a non-member**, and no
  rows for a NULL subject. That is a genuine, fail-closed membership predicate.
* The closure's own assertion B accepts it by name:
  `p.prosrc !~* 'assert_business_access|is_business_member|auth\.uid\(\)|get_current_staff|has_business_role|…'`.
  The "offender" measurement was marker-based (`assert_business_access` only),
  i.e. narrower than the closure's own invariant.
* `anon` is revoked from both in `function_privilege_closure`, so the browser
  cannot reach them without a session.

**Evidence produced for this handover** — `scripts/check_final_authorization_state.py`
resolves every grant in the reviewed set in apply order against the **last**
definition of each function in the chain, and re-evaluates the closure's
assertion against the final state:

```
# final-state authorization: 117 signatures resolved, 41 SECURITY DEFINER grants inspected
# ok: every authenticated-callable SECURITY DEFINER RPC taking p_business_id carries a membership predicate in its final body
# self-test: predicate removal detected on run_business_health_audit(uuid) (negative control, 1 offender)
exit 0
```

The built-in negative control re-runs the identical evaluation with the
predicate stripped from `run_business_health_audit` and **must** report the
offender — so the check is proven discriminating, not vacuously green. Wired
into the guard suite (guards 42 → 50).

**Residual, honestly stated:** this is static evidence over the chain, not a
runtime `has_function_privilege` measurement against a database. Runtime
effective-privilege evidence still requires an authorized rehearsal — see §9.

---

## 8. Verification actually executed on the candidate

| Check | Command | Result |
| --- | --- | --- |
| plan vs approved vs runbook | `python3 scripts/validate_convergence_plan.py` | **rc=0** (38) |
| approval snapshot | `python3 scripts/approve_convergence_plan.py --check` | **rc=0** |
| dependency ordering | `python3 scripts/check_convergence_order_dependencies.py` | **rc=0** (2 in-body table refs noted UNVERIFIED, both `staff`, created outside the set) |
| apply atomicity | `python3 scripts/check_apply_atomicity.py` | **rc=0** |
| convergence guard suite | `bash scripts/test_convergence_guards.sh` | **rc=0 — 50 ok / 0 failed** |
| final-state authorization | `python3 scripts/check_final_authorization_state.py` | **rc=0** + negative control |
| frontend repair reproducibility | `python3 scripts/generate_frontend_contract_repair.py --check` | **rc=0 — 90 columns** |
| dependency integrity | `node scripts/verify-dependency-integrity.mjs` | **rc=0** — 41 declared packages |
| governance engine | `python3 scripts/governance/test_governance_engine.py` | **rc=0** — all assertions |
| typecheck | `npm run typecheck` (`tsc -b --force`) | **rc=0** |
| unit suite | `npm run test:unit` | **rc=0 — 1676 passed / 1676, 191/191 files, 221 s** |
| install | `npm ci` | **rc=0** (lockfile unchanged) |

Checks that **could not be run** (do not read as passes): GitHub Actions
execution, PR head/mergeability inspection, runner inventory, the PG17/production-shape
rehearsal (no docker daemon and no `psql`/`initdb` on this runner), and every
live-database probe.

---

## 9. Remaining-blocker ledger

| # | Blocker | Category | Owner | Evidence required to close |
| --- | --- | --- | --- | --- |
| 1 | Candidate not on a remote branch (push is an authorized deliverable but the ref did not exist before this work order) | CI / release governance | Integration owner | `git ls-remote` showing `integration/ads-gate-candidate-2026-10-26` at the recorded SHA |
| 2 | PR heads, mergeability, check runs and runner inventory unreadable (repo is private; no read credential) | CI / release governance | Integration owner | least-privilege **read-only** `repo` credential used via the approved mechanism; PR table for #617/#619/#620–#625/#627/#628/#630/#631 |
| 3 | GitHub Actions allocates no runner (`runner_id: 0`, `steps: 0`) | CI / release governance | Repo owner | a real workflow run with allocated steps — **no repo-side change fixes this**; no billing change without owner approval |
| 4 | Three reported commit lines unpushed: `9a29d9b2` (CL-58), `0ff325a2`/`55b37d50`/`4e796e91` (Session 9), `be3badd5` (Session 4) | evidence integrity | those sessions' authors | the SHAs appearing on a remote ref, then diffed against this candidate for duplicate/overlapping work |
| 5 | Plan cannot be regenerated from a clean checkout: `verification_report.json` is gitignored (`.gitignore:32`) and `column_drift_report.json` still carries the committed `https://example.supabase.co` placeholder, so `plan_migration_convergence.py` refuses | migration provenance | Integration owner + owner of the probe inputs | an authorized **read-only** live probe whose report is committed (or a documented decision on how provenance is pinned) so the plan is re-derivable byte-identically |
| 6 | 90-column frontend repair **not rehearsed** — no docker/psql on this runner | production schema | Developer 4 / DBA | PG rehearsal of the 38-set on a production-shaped restore, `ON_ERROR_STOP=1`, 38/38 applied, `--check` clean afterwards |
| 7 | Rehearsal fidelity: prior PG17 dump had 0 ACL entries, synthetic rows, no Supabase-managed schemas | production schema | Developer 3 + DBA | an authorized, production-faithful snapshot (schema **and** ACLs) with data-content certification separated from DDL certification |
| 8 | Runtime effective-privilege proof (§7 is static) | security | Developer 4 | post-apply `has_function_privilege` + call-level tests for `enforce_approval`, `run_business_health_audit`, and the 8 SQL-language RPCs |
| 9 | 3 undeclared frontend references (allowlisted out of the repair) | core product | Owner | decision per reference: declare the column, or fix `src/` |
| 10 | Behavioural change on the money path inside the prerequisite (`enforce_subscription_checkout_rate_limit()` trigger), flagged in the file itself | deployment / production verification | Owner | explicit review sign-off before any apply |
| 11 | **CL-12 live convergence** — production still carries the missing objects / drift; freeze active | production schema | Owner | authorized apply of the approved 38-set + read-only re-verification |
| 12 | Recovery path (managed PITR / restore) unproven; PR #628 authenticated browser journeys; notification PR duplication; export-functionality defect; LC-01 decision; deployed edge functions + payment/email journeys | deployment & owner decisions | Owner | carried forward unchanged from `CLOSURE_LEDGER_2026-10-16.md` — not re-opened, not closed by this work order |

**Ads Gate: NO-GO.** This candidate is reproducible and its local gates are
green; it is not certified, not applied and not deployed.

---

## 10. Handover to Developer 4

Reproduce from a clean checkout:

```
git clone <repo> && git checkout integration/ads-gate-candidate-2026-10-26   # expect 3e18f91b…
npm ci
python3 scripts/validate_convergence_plan.py          # expect 0
python3 scripts/approve_convergence_plan.py --check   # expect 0
bash scripts/test_convergence_guards.sh               # expect 50 ok / 0 failed
python3 scripts/check_final_authorization_state.py    # expect 0 + self-test line
node scripts/verify-dependency-integrity.mjs          # expect 0
npm run typecheck && npm run test:unit                # expect 0 / 1676 passed
```

Judge this candidate on the evidence above, not on this document. Every number
in §8 was produced on the candidate's own tree during this work order; every
line in §8's "could not run" column and every row of §9 is an open item.