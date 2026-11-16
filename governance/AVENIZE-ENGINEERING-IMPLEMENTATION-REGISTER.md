# Avenize Engineering Excellence — Implementation Register

**Baseline:** `main` at `ac47415d0a2173cb35f27fc6c0da735d28c5ee85`  
**Tree:** `24d515e717eb226b14943a840e09ab8a8b5a3d37`  
**Working branch:** `governance/engineering-excellence-v1`  
**Last reconciled:** 2026-11-14  
**Rule:** A status describes evidence available at this baseline; it is not a claim about production unless explicitly stated.

## Status vocabulary

- **IMPLEMENTED / SOURCE-VERIFIED** — source or policy exists and has been read at the recorded baseline.
- **PARTIAL** — some controls exist; coverage or enforcement is incomplete.
- **BLOCKED** — a named prerequisite prevents execution.
- **NOT VERIFIED** — evidence has not been obtained.
- **OPEN** — implementation is required.
- **CLOSED** — exact acceptance criteria and evidence are recorded.

No status may be upgraded from BLOCKED, NOT VERIFIED or OPEN based on documentation alone.

## Baseline findings

| Area | Evidence at baseline | Status | Engineering consequence |
|---|---|---|---|
| Repository identity | Private repository `akinsify00511-cpu/fabric`; default branch `main`; connector has admin/push permissions | SOURCE-VERIFIED | This register is scoped to the correct repository only. |
| Main branch protection | GitHub branch endpoint reports `protected: false`, protection `enabled: false`, required checks enforcement `off` | OPEN · R0 | Main is not protected by branch rules at this baseline. Configure rules in repository settings and independently read them back; do not claim CI enforcement before then. |
| Security architecture | `docs/security/AVENIZE_SECURITY_ARCHITECTURE.md` defines defence-in-depth, RLS as authorization boundary, Edge Function auth matrix, webhook and storage controls | PARTIAL | Architecture exists; live configuration and comprehensive implementation evidence must be reconciled. |
| AI governance | `docs/ai/AVENIZE_AI_GOVERNANCE.md` exists | PARTIAL | Extend to engineering agents, repository permissions, prompt injection, isolation, approvals and independent review. |
| Feature completeness | `governance/AVENIZE-STANDALONE-FEATURE-STANDARD.md` defines 23 capability layers and no-false-green status rules | SOURCE-VERIFIED | Reuse it; do not create a competing feature standard. |
| Governance engine | `scripts/governance/avenize_governance.py` and validators exist | PARTIAL | Map new controls into the existing deterministic engine instead of adding a second verdict engine. |
| Local verification | `scripts/verify-local-ci.sh` exists and distinguishes PASS/FAIL/SKIP/BLOCKED | SOURCE-VERIFIED | Confirm its exact current gate coverage and use it on an integrated candidate. |
| Hosted CI | Open PR #728 reports exact-head Actions blocked before steps (`runner_id=0`, `steps=[]`); prior closeout documents a zero-cost local route | BLOCKED · R1 | Do not treat red zero-step workflows as test failures or passes. No paid runner/billing change. |
| Migration chain repeatability | Open PR #732 reports fresh PG15 apply 466/466, second apply 374 success / 92 failures, with privilege/policy deltas | FAIL REPORTED · R0 | Treat repeatability as a blocker pending independent reproduction and remediation plan. No production migration. |
| Migration file placement | Open PR #731 adds a fail-closed migration-location guard; PR is draft/unmerged | PARTIAL | Review exact PR head and test before deciding whether to integrate; do not duplicate its implementation. |
| Tenant isolation | Open PR #726 reports broad active-business scoping changes and local harness evidence; exact-head Deno/CI and independent review remain pending | PARTIAL / NOT CERTIFIED · R0 | Preserve PR isolation; verify negative controls and all async/storage/search paths before acceptance. |
| Core workflow closure | Open PR #728 reports HR, meetings, finance and payroll work; exact-head CI, DB, browser and independent review remain pending | PARTIAL / NOT CERTIFIED · R1/R0 | Do not merge or deploy based on author report alone. |
| Mobile shared core | Open PR #727 establishes a Rust mobile bridge contract; certification and platform integration remain pending | PARTIAL / NOT CERTIFIED | Preserve React + Capacitor compatibility; no native/store release implied. |
| Release and customer-safe change policy | Existing feature standard and operational runbooks provide partial controls | PARTIAL | This new parent standard defines lifecycle; machine enforcement remains open. |
| Production observability and SLOs | Existing health/observability assets require reconciliation | NOT VERIFIED | Inventory actual signals, ownership, alert routing and baseline before defining targets. |
| Backup restoration / DR | No current exact evidence was examined in this baseline pass | NOT VERIFIED · R0/R1 | Require a non-production restoration exercise and recorded RPO/RTO before high-risk release certification. |
| Privacy/compliance mapping | Existing compliance and data-lifecycle materials exist, but current coverage was not fully reconciled | NOT VERIFIED | Map applicable obligations to data flows and controls; do not make blanket certification claims. |

## Work breakdown and acceptance criteria

### Workstream A — Governance and repository controls

| ID | Task | Priority | Acceptance criteria | Status |
|---|---|---:|---|---|
| GOV-01 | Publish parent Engineering Excellence Standard | P0 | Approved scope, authority boundaries, risk tiers, lifecycle, evidence vocabulary and links to canonical standards | IMPLEMENTED on working branch; PR review pending |
| GOV-02 | Establish protected main rules | P0 | Require PRs; block force pushes/deletion; require current review and named status checks; verify settings by read-back | OPEN · repository settings action |
| GOV-03 | Reconcile CODEOWNERS and risk-aware PR template | P0 | Existing `.github/CODEOWNERS` assigns repository-wide and sensitive-path ownership; PR template now requires impact, tier, tests, compatibility, recovery and evidence. Branch protection is still required for enforcement. | PARTIAL |
| GOV-04 | Add change/risk register schema | P1 | Machine-readable record validates owner, tier, affected surfaces, tests, rollback and exceptions | OPEN |
| GOV-05 | Map standards into existing governance engine | P0 | Deterministic checks fail closed on missing release evidence; no duplicate verdict system | SOURCE IMPLEMENTED; EXECUTION PENDING |
| GOV-06 | Add PR change-contract CI check | P0 | PR body declares risk, owner, scope, customer impact, data compatibility, security, evidence status and recovery; validator has seven tests and a CI job. Merge enforcement still requires branch protection. | SOURCE-VERIFIED; 7/7 ISOLATED TESTS PASS; CI JOB NOT EXECUTED; NOT MERGE-ENFORCED |
| GOV-07 | Add fail-closed engineering governance regression tests | P0 | Missing standard, PR contract, validator tests or CI wiring fails the existing governance engine; negative controls cover missing assets and missing CI enforcement | SOURCE IMPLEMENTED; EXECUTION PENDING |

### Workstream B — Security and adversarial assurance

| ID | Task | Priority | Acceptance criteria | Status |
|---|---|---:|---|---|
| SEC-01 | Reconcile attack surface and trust boundaries | P0 | Existing threat model, SECURITY DEFINER inventory and RPC attack matrix provide partial coverage; complete route/table/policy/storage/Worker/identity ingress mapping and live reconciliation remain required | PARTIAL; source review found inventory heuristics overstate assurance: grant/revoke state is not effective privilege calculation; signature-level grant mapping is absent; identity-pattern matches are not proof of authorization. Generator labels corrected on working branch; catalog-level reconciliation and independent validation remain open |
| SEC-02 | Tenant isolation regression matrix | P0 | Positive and negative tests across UI/API/RPC/Edge/storage/search/jobs/exports/AI; cross-tenant access denied | PARTIAL; PR #726 requires independent validation |
| SEC-03 | Privileged identity and secrets lifecycle | P0 | Least privilege, MFA, service identity inventory, rotation/revocation and exposure scans evidenced | PARTIAL |
| SEC-04 | Red-team authorization and safe test plan | P1 | Written scope, synthetic identities/data, allowed techniques, rate ceilings, stop conditions, evidence handling and production boundary | IMPLEMENTED IN SOURCE; independent review and campaign authorization pending |
| SEC-05 | Vulnerability remediation lifecycle | P1 | Severity, owner, SLA, exception expiry, fix and retest tracked end-to-end | OPEN |
| SEC-06 | Supply-chain provenance | P1 | Lockfile, pinned actions, dependency review, SBOM and artifact provenance checks | PARTIAL |

### Workstream C — Change, release and customer experience

| ID | Task | Priority | Acceptance criteria | Status |
|---|---|---:|---|---|
| CHG-01 | Parent change lifecycle and customer protection contract | P0 | Intake through closeout; compatibility and customer impact are mandatory | IMPLEMENTED on working branch; PR review pending |
| CHG-02 | Risk-aware release evidence gate | P0 | Exact SHA/tree, test evidence, independent review and recovery evidence required by tier | OPEN |
| CHG-03 | Feature-flag governance | P1 | Safe defaults, owner, scope, expiry, kill switch, audit and stale-flag removal | OPEN / reconcile existing implementation |
| CHG-04 | Web/mobile compatibility matrix | P1 | Supported client versions and API contracts tested through release windows | OPEN |
| CHG-05 | Critical customer journey regression suite | P0 | Login, workspace switch, CRM, project/task, finance/payroll, meeting/action and offline/mobile journeys covered | PARTIAL |
| CHG-06 | Progressive Cloudflare release and rollback | P0 | Supported gradual rollout/rollback procedure is tested in non-production and observed | NOT VERIFIED |
| CHG-07 | Database Expand-Migrate-Contract checks | P0 | Fresh apply, repeat, upgrade, invariant, lock-duration and recovery tests; destructive contract blocked without approval | FAIL REPORTED; PR #732 evidence needs reproduction |

### Workstream D — Reliability, data and operations

| ID | Task | Priority | Acceptance criteria | Status |
|---|---|---:|---|---|
| REL-01 | Define SLI/SLO/error budgets for critical journeys | P1 | Measurable objectives, source, owner, alert and review cadence | OPEN |
| REL-02 | Dependency failure and graceful degradation | P1 | Critical dependencies have timeouts, bounded retries, idempotency and degraded-mode tests | OPEN |
| REL-03 | Backup restore and disaster recovery | P0 | Isolated restore succeeds; integrity reconciled; RPO/RTO measured and documented | NOT VERIFIED |
| DATA-01 | Data classification, lineage and retention map | P1 | Sensitive data inventory, purpose, owner, retention, export/deletion and legal hold mapped | OPEN |
| DATA-02 | Financial and business invariant suite | P0 | Ledger, invoice, payment, payroll, inventory and approval invariants have reconciliation/negative tests | PARTIAL |
| OPS-01 | Incident response playbooks | P1 | Severity, on-call, containment, evidence, communications, recovery and postmortem templates tested | PARTIAL / reconcile existing governance engine |
| OPS-02 | Vendor and third-party register | P2 | Critical providers, data flows, access, failure modes, owner and exit strategy recorded | OPEN |
| OPS-03 | Operational knowledge/runbooks | P1 | Critical deploy, rollback, restore, rotate, investigate and incident tasks reproducible by another engineer | PARTIAL |

### Workstream E — AI and compliance

| ID | Task | Priority | Acceptance criteria | Status |
|---|---|---:|---|---|
| AI-01 | Engineering-agent permission model | P0 | Separate inspect/implement/test/review/approve permissions; human approval for privileged actions | PARTIAL |
| AI-02 | Prompt-injection and untrusted-content controls | P1 | Repository/issues/tool output cannot override system policy; secret and tenant leakage tests pass | PARTIAL |
| AI-03 | Agent action audit and reproducibility | P1 | Agent identity, task, changed files, commands, exact SHA and outcomes recorded | OPEN |
| CMP-01 | Applicable compliance/data-flow mapping | P1 | Requirements mapped to jurisdictions, data categories, processors, controls and evidence owners | OPEN |

## Execution order and stop rules

1. Finish GOV-01/02/03/05 and CHG-01/02 before declaring the release process governed.
2. Address R0 tenant isolation, identity, secrets, database and financial integrity before R1/R2 enhancements.
3. Reproduce the reported migration repeat failure on an isolated disposable database before changing the chain.
4. Establish restore evidence and critical customer journey coverage before progressive production release.
5. Continue into reliability, AI, compliance and vendor controls after the P0 foundations.

**Never** merge, deploy, apply production migrations, write production data, change billing or initiate live payment transactions as part of this register without the explicit authorization required by the operating constraints.

## Evidence ledger

### SEC-01 source review update — 2026-11-14

- Reviewed `scripts/security_inventory.py`, generated `supabase/security/RPC_ATTACK_MATRIX.md`, and `tests/database/04_rls_attack_suite.sql` on `main`.
- Confirmed scanner limitations: grant and revoke statements are not replayed into effective privilege state; grants are grouped by function name rather than full signature; broad identity-token patterns can produce false assurance; SQL regex parsing is not a PostgreSQL catalog substitute.
- Working-branch correction removes the generic `token` identity signal and labels output as heuristic triage rather than confirmed vulnerability/authorization proof.
- This correction does not yet implement signature-accurate privilege reconstruction. Effective grants must be verified from PostgreSQL catalogs on an isolated target before any revoke/grant remediation.
- CI run `43575373891` and security runs `43575373920`, `43575374028`, `43575373905`: jobs returned `steps: null`; execution not demonstrated. Security battery's Nuclei and ZAP jobs were skipped; no live scan is evidenced.
- Production database, production data, live attack campaign, main branch and deployment were not touched.


For every closed item, append:
- item ID and acceptance criteria;
- repository/branch and exact commit + tree SHA;
- commands and tool versions;
- PASS/FAIL/BLOCKED/NOT RUN/UNKNOWN per gate;
- raw evidence artifact paths or immutable run links;
- reviewer identity and whether review was independent;
- production verification status, if applicable;
- residual risks and follow-up issue.

A PR description is an author report until its evidence is independently reproduced. A CI run with zero steps is not execution. A local result is not production proof.


### SEC-01 implementation follow-through — 2026-11-14

- Reworked `scripts/security_inventory.py` to report static triage only, remove generic token-text identity matching, retain ordered explicit EXECUTE/ALL GRANT and REVOKE statements with exact textual signatures, and stop presenting name-level migration grants as effective privileges.
- Explicit privilege statements are deliberately not joined to function definitions because the parser does not yet canonicalize PostgreSQL identity argument types. Default privileges, role inheritance, ownership and schema privileges remain outside this static report.
- Added `tests/test_security_inventory.py` covering token false-signals, identity-signal semantics, ordered grant/revoke event retention and overload separation.
- Existing generated inventory and attack matrix are marked stale pending execution of the revised generator. They must not be used for access decisions until regenerated and reviewed.
- Verification status: source read-back only. The new four tests have NOT RUN; GitHub Actions execution is still not demonstrated. No catalog query or effective-privilege assertion is claimed.
- Next required step: run the focused tests and generator against a clean repository checkout; compare outputs; then query `pg_proc`, `pg_namespace`, `pg_roles`, `pg_auth_members`, `pg_default_acl`, `pg_class`/schema ACLs and `has_function_privilege` on an isolated PostgreSQL 15/17 database. Do not remediate grants until the catalog evidence is reconciled.


## SEC-01 follow-on implementation — 2026-11-14

- Extended `scripts/security_inventory.py` to surface, without interpreting, ACL/function-lifecycle constructs outside its supported explicit-function GRANT/REVOKE model: `ALTER DEFAULT PRIVILEGES`, `GRANT/REVOKE ... ON ALL FUNCTIONS`, `ALTER FUNCTION`, and `DROP FUNCTION`.
- The generated SECURITY DEFINER inventory now includes a separate manual-review section and count for these unmodeled statements. This reduces silent omission; it does not calculate effective privileges or prove coverage of dynamic SQL, non-migration changes, role inheritance, ownership, schema ACLs, or default privileges.
- Added a fifth focused regression test asserting that all four unsupported construct families are surfaced and that a normal explicit-function GRANT is not misclassified.
- Source read-back confirmed the detector patterns, generated-report section, summary count, and regression-test presence at head `79b24af3bbc9539622a3abdee2c4d1e403d57a4b`.
- Test execution: NOT RUN. The latest exact-head CI run `43576058978` returned 15 jobs with zero steps and no runner assignment; security/CodeQL jobs also report zero steps. This is infrastructure execution failure, not a code pass or a security finding.
- The PR remains draft and unmerged. No generated reports were regenerated because the generator could not be executed. No database/catalog access, privilege changes, production activity, or main-branch changes occurred.
- Next: obtain a real execution environment for Python tests and generator run; then reconcile surfaced statements and inspect PostgreSQL 15/17 catalogs in an isolated database before making any authorization change.


## SEC-01 catalog verification artifact — 2026-11-15

- Added `tests/database/security_effective_rpc_privileges.sql`, a read-only PostgreSQL catalog evidence query intended for isolated PostgreSQL 15 and 17 rehearsals.
- It reports SECURITY DEFINER functions/procedures by full PostgreSQL identity arguments; effective EXECUTE and schema USAGE separately for `anon`, `authenticated`, and `service_role`; direct routine ACL entries including PUBLIC; schema USAGE ACL entries; role memberships; and default routine privileges for future objects.
- The query deliberately performs SELECTs only. It does not alter grants or roles and must not be run against production as part of this workstream.
- Source-level review only. SQL execution, PG15/17 compatibility, result reconciliation, and independent review remain NOT VERIFIED because no runner/database execution environment is currently available.


## SEC-01 callable-path completeness correction — 2026-11-15

- Refined `tests/database/security_effective_rpc_privileges.sql` to report database CONNECT independently and require all three conditions—database CONNECT, schema USAGE, and routine EXECUTE—for its combined callable-path indicator.
- This avoids overstating routine reachability based on EXECUTE plus schema USAGE alone. The query remains read-only and is still source-reviewed only; PostgreSQL 15/17 execution and result reconciliation remain NOT VERIFIED.



### SEC-01 exact-head follow-through — 2026-11-15 (repository read-back)

- PR #733 remains open, draft and unmerged. At evidence capture, branch `governance/engineering-excellence-v1` was at `27b871b5a18fcbe3c60a6d6fc1ad27cf8b10f379`, compared with base `ac47415d0a2173cb35f27fc6c0da735d28c5ee85`: 56 commits ahead, 0 behind. This entry records the inspected predecessor; subsequent evidence-ledger commits necessarily advance the branch.
- The latest source contains six focused tests in `tests/test_security_inventory.py`, including the added assertion that `business_id` parameter detection is surfaced by the static classifier. All six remain NOT RUN; source read-back is not execution.
- Latest exact-head CI run `43674306780` returned 17 jobs, all with `steps: null`; build and Playwright were skipped. Latest security certification run `43674306866` returned seven jobs with `steps: null`. Latest adversarial battery `43674306785` returned zero-step failures for repository/source checks and skipped both Nuclei and OWASP ZAP. CodeQL run `43674306792` also returned `steps: null`. These are runner-allocation/execution failures, not code-test outcomes or vulnerability findings.
- Read-only SQL artifact `tests/database/security_effective_rpc_privileges.sql` now includes effective database CONNECT, schema USAGE and routine EXECUTE checks, combined into `effective_callable_path`. The SQL remains source-reviewed only; PostgreSQL 15/17 execution and result reconciliation are NOT VERIFIED.
- Evidence-quality limitation: the role-membership query lists membership edges directly touching `anon`, `authenticated`, or `service_role`; it does not enumerate every transitive membership path. Treat that result as a direct-edge diagnostic only. The `has_function_privilege` and `has_database_privilege` checks are the effective privilege outputs; role-closure completeness still requires separate review.
- Generated security reports remain stale until the revised generator is actually run and its outputs reviewed. No test, scan, SQL execution, effective-privilege reconciliation, independent review, or production verification is claimed.
- No production database, customer data, grants, roles, deployment, main branch, merge, billing, or payment operation was touched.
- Next acceptance steps remain: obtain a zero-cost execution environment; run the six focused tests plus governance/PR-contract tests; run and review the generator outputs; execute the catalog query on isolated PostgreSQL 15 and 17; reconcile effective access and tenant authorization; remediate only catalog-confirmed defects; obtain independent review.


### SEC-01 catalog-query evidence wording hardening — 2026-11-15

The read-only PostgreSQL catalog query now labels its `pg_auth_members` output precisely as direct role-membership edges touching the application roles, not a transitive membership closure. The query comment directs reviewers to treat `has_function_privilege`, `has_schema_privilege` and `has_database_privilege` as the effective access checks for the named application roles. This avoids overstating the diagnostic membership listing across PostgreSQL 15/17 membership semantics.

Source commit: `68672b8480c7db3daeec845ad86084a262bcb90a`. File read-back confirms the wording. Query remains NOT EXECUTED on PostgreSQL 15 or 17; this is documentation/source-quality correction only.
