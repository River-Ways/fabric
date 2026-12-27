# Zero-cost Supabase security closure — live RPC audit

**Date:** 2026-12-27  
**Execution policy:** existing Supabase plan only; no plan upgrade, no paid provider, no production mutation.  
**Repository base:** Ads Gate r4 candidate `3f7768c40bf1daeaf2575f3b3e7bfd2913f3672d`.  
**Branch:** `security/zero-cost-supabase-rpc-audit-20261227`.

## 1. Purpose

Close the database/RPC security evidence gaps without purchasing Supabase features or replacing the current platform. Distinguish actual exposure from generic advisor warnings. Never mass-revoke function permissions or add RLS policies merely to silence an advisor.

## 2. Read-only live inspection

The connected Supabase projects were inspected using read-only schema, advisor and catalog queries.

| Project | Public tables observed | RLS enabled | Advisor observations |
|---|---:|---:|---|
| `avenize-staging` (`dirvyyngmsmphtgvkjoh`) | 9 | 9 | 7 authenticated-executable SECURITY DEFINER functions; one RLS-enabled/no-policy informational finding |
| `akinsify00511-cpu's Project` (`kgsgqvatyleetyquffya`) | 540 | 540 | 14 anon-executable and 323 authenticated-executable SECURITY DEFINER functions; one RLS-enabled/no-policy informational finding; leaked-password protection disabled |

A direct `pg_proc` catalog query on the larger project returned:

- 563 SECURITY DEFINER functions in `public`.
- 14 executable by `anon`.
- 323 executable by `authenticated`.
- 0 SECURITY DEFINER functions missing a function-level `search_path` setting.
- 21 SECURITY DEFINER functions deliberately set an **empty** `search_path`; 3 have had their live definitions inspected so far (`apply_payment_refund`, `validate_finance_global_dimensions`, `validate_global_business_structure_links`). The other 18 are now an explicit review queue.

An empty function-level `search_path` is not automatically unsafe: it removes ambient schema lookup and requires object references to be schema-qualified. The 3 inspected definitions use explicitly qualified `public.` table references. We have not yet established that the remaining 18 consistently qualify every relation, function, type and operator. This is a separate hardening mode from a missing setting. The SQL inventory reports empty and missing settings separately.

These are current live observations at 2026-12-27 and are not migration-chain or fresh-database proof. Table RLS being enabled does not by itself prove correct policies, grants, views, storage rules or RPC authorization.


### Migration-ledger identity and exact content comparison

A read-only query returned **498 applied migration-ledger rows**, latest version 20261225210000. The candidate branch contains **484 SQL migration files**, of which **321** have a 14-digit timestamp prefix.

The earlier comparison of schema_migrations.version directly against timestamp prefixes produced 432 apparent missing versions and 255 apparent unapplied files. **Those figures are withdrawn as a migration-drift finding.** The applied version, logical name and repository filename prefix are separate identifiers.

We then performed a byte-exact comparison. For every single-statement ledger row, PostgreSQL computed the Git blob SHA-1 of the stored SQL payload using Git's `blob <length> NUL <content>` format. Those hashes were compared against GitHub's blob SHA for all 484 candidate-branch migration files. Results:

- **498** live ledger rows: **493** contain one SQL statement and **5** have empty statement arrays.
- **30 ledger rows** match repository SQL byte-for-byte, representing **29 unique repository files**. One exact file is represented by two ledger rows.
- **183** ledger rows have a normalized logical-name candidate in the repository. Only **25** of those candidates are byte-identical; **158** have the same normalized name but different SQL content.
- **310** single-statement ledger rows have no normalized filename candidate.
- **455 of 484 repository files** are not byte-identical to any stored live ledger payload.

These are source-history reconciliation results, **not a count of migrations that must be applied**. A byte mismatch can mean the repository file was edited after application, a historical migration was applied from another source, a migration was renamed, or the live ledger contains an out-of-band SQL payload. A repository file without an exact ledger match may be new or may have been applied under a different name. None of these counts authorizes a replay.

The difference is concrete even in the oldest migration set: the current `001_initial_schema.sql` and `004_tasks_merit_cashflow.sql` files do not match their similarly named live ledger payloads. We also checked the available historical Git revisions for those files; those revisions did not match the stored ledger payloads either. This is evidence of divergent migration provenance, not proof that the current database schema is wrong. In the examples checked, the live ledger version predates the first Git commit of the corresponding repository file: `fabric_layer1_core_schema` (ledger 2026-07-30 19:58; file first committed 2026-07-31 14:33), `fabric_tasks_merit_cashflow` (ledger 2026-07-31 12:06; file first committed 2026-07-31 22:18), and `presence_field_schema` (ledger 2026-08-17; file first committed 2026-08-18). This supports the hypothesis that at least part of the historical SQL was applied from a source outside the repository and committed later in altered form.

The read-only SQL inventory now emits the ledger's exact Git blob SHA-1 (`git_blob_sha`) alongside the version, logical name, statement count and MD5. The repository now includes `scripts/reconcile_supabase_migrations.py`, which consumes that export and compares it with the local migration directory. It reports exact content matches separately from normalized-name candidates and explicitly warns against replaying mismatches. Export the rows from section 5 of `supabase/security/zero_cost_live_rpc_audit.sql` as JSON, then run `python scripts/reconcile_supabase_migrations.py --ledger-json /path/to/ledger-export.json --migrations-dir supabase/migrations` to reproduce the comparison.

**Recovery coverage update:** 30 ledger rows are byte-identical to SQL files in the runnable migration directory, and 133 additional applied rows now have exact SQL payloads preserved in the non-runnable archive: **163 applied ledger rows have exact SQL payloads preserved in source control**. Within the 130 P0/P1/security/RPC/tenant/payment name-pattern rows, 127 are now preserved in the archive, one is already byte-identical in the runnable migration directory, and two ledger rows have empty statement arrays with no SQL payload to recover. The archive is deliberately focused on high-risk security and tenant-boundary migrations; the remaining history is still being recovered and classified.

**Next closure requirement:** identify the origin or historical source for the 463 single-statement ledger rows without an exact current-file match, prioritizing migrations that define or alter security boundaries, payment writes, tenant isolation and SECURITY DEFINER functions. Preserve their SQL as an archive outside `supabase/migrations/` if recovery is needed; do not reintroduce them into the runnable migration directory. Do not mutate the live ledger or replay any migration as part of reconciliation. A read-only content scan of all 493 stored SQL payloads found no obvious credential-assignment or common token-format literals. It did find 164 INSERT/seed candidates and three email-literal candidates (domains: gmail.com, avenize.com and example.com). The five empty-statement ledger rows are now classified: three (20261225190000 `conversion_identity`, 20261225200000 `settle_payment_atomic`, 20261225210000 `refund_integrity`) have corresponding same-version repository SQL files. Live read-only checks confirm their key tables/functions exist; both tables have RLS enabled and no direct anon/authenticated SELECT/INSERT/UPDATE/DELETE privileges, and the three functions are executable only by `service_role`. This is live object/ACL evidence, not proof that every statement in those files was applied. The other two empty rows (20260912112000 `close_remaining_public_tenant_boundaries` and 20260912112500 `close_remaining_cross_tenant_browser_writes`) have no matching source file in the candidate repository or GitHub code search; their SQL payloads cannot be recovered from the ledger. The four duplicate logical names in the live ledger are also classified: `control_plane_certification_admin_bridge` and `operational_intelligence_case_lifecycle_owner_audit_fix` each have two distinct payloads, both now archived; `production_authenticated_rpc_surface_hardening` has two identical payloads, both archived by version; `quote_portal_contract_closure` has two identical payloads matching the same repository SQL file. Duplicate names are therefore not being mistaken for missing migrations. Therefore, exporting the full SQL history into the repository is deliberately gated on reviewing seed statements and the Gmail-address occurrence; the current work records hashes and provenance only and does not copy potentially personal seed content into Git.

### Migration payload comparison — reproducible report

The repository now includes `scripts/reconcile_supabase_migrations.py` and focused tests. Its exact identity check uses Git's blob SHA-1 over the stored SQL text. Filename normalization is a diagnostic hint only; it is never proof that a migration was applied or missing.

Using the script's normalization rules on the current 498-row live ledger and 484-file candidate directory:

- **498** ledger rows: **493** have one stored statement and **5** have empty statement arrays.
- **30** ledger rows match repository SQL byte-for-byte, representing **29 unique repository files** (one exact file is represented by two ledger rows).
- **183** ledger rows have a normalized logical-name candidate in the repository; **25** are byte-identical and **158** have the same normalized name but different content.
- **310** ledger rows have no normalized filename candidate.
- **455 of 484** repository files are not byte-identical to any stored live ledger payload.

A separate exploratory normalization that strips broader punctuation/timestamp forms produced 186/161/312. Those broader counts are not the canonical report; use the checked-in script's stable normalization and its output for repeatable reporting. Neither set of filename counts is a list of migrations to replay.

The exact-hash results establish a provenance gap, not semantic schema drift. For each same-name mismatch, a reviewed semantic diff is still required. For no-name matches, retrieve the historic payload, identify its origin, and classify whether it was a legacy pre-rebuild migration, renamed/edited migration, or an out-of-band application. Preserve source evidence outside the runnable migration directory. Do not rewrite live ledger rows, mark versions applied/unapplied, or replay any historical payload.

### Confirmed historical security-migration payload loss and archival recovery

A focused review of the security migration family found six current migration files that are **provenance markers**, not the SQL that was applied in the live ledger. For these six entries, the ledger stores substantive SQL (function definitions and/or EXECUTE privilege changes), while the current same-name repository files contain only short contract-existence checks:

- 20260914165225 — `harden_security_and_sso_privileged_functions`
- 20260914165608 — `security_privileged_identifier_binding_v1`
- 20260914165656 — `security_sarah_server_side_intent_v1`
- 20260914165734 — `security_cross_entity_reference_binding_v1`
- 20260914165822 — `security_auth_rate_limit_reset_boundary_v1`
- 20260914165845 — `security_internal_rpc_boundary_v1`

Git history shows these marker files were added on 14 September as “restore … migration provenance” commits; they were not content-preserving edits of the earlier applied SQL. The live ledger retains the original payloads. This is a concrete example of the 158 same-name byte-different pairs and demonstrates why a filename-only inventory is inadequate.

**Recovery performed:** exact ledger payload copies for all six versions have been added under `docs/security/migration-ledger-archive/` as `.sql.txt` archival artifacts. They are explicitly labelled archival-only and must not be placed in `supabase/migrations` or replayed. This restores source-control evidence without mutating the migration chain or production database. Each archive artifact was independently verified against its matching live ledger row: after stripping the standard archival-only header, all **6/6** SQL payloads have an identical Git blob SHA-1 to the stored statement. The reconciliation script now supports `--archive-dir` and validates the archive payload separately from runnable migration files. The recovery was expanded beyond the initial six: **35 additional high-priority P0/P1 and security/RPC migration payloads** were archived, covering 12 P0 tenant/RLS/RPC controls, 11 P1 module/tenant controls, and 12 further finance, invite, staff, signature and internal-sink security controls. All 35 were individually checked against their live ledger row using Git blob SHA-1 after removing the archive header. The archive now contains **41 historical SQL payloads, verified 41/41 exact**. These are forensic source snapshots only; none is in the runnable migration directory. A further **24 high-priority hardening payloads** have since been recovered and independently hash-verified: 12 RPC/privilege/invoice/subscription controls from the 16–17 August history and 12 invoice/platform-admin/meeting/internal-RPC controls from the 18 August–1 September history. The archive now contains **65 historical SQL payloads, verified 65/65 exact**. All remain non-runnable archival artifacts. A further four P1 production-backfill/schema payloads were reviewed: they contain DDL rather than embedded customer rows or credential literals, and all four have been preserved and hash-verified. The archive now contains **133 historical SQL payloads, verified 133/133 exact**.

**Read-only live ACL spot check after archival:** the current database reports `reset_auth_rate_limit(text,text)`, `provision_sso_user(uuid,text,text,text,jsonb)`, and `run_report(uuid)` executable by `service_role` but not `anon` or `authenticated`; `acknowledge_incident(uuid,text)` is executable by `authenticated` and `service_role` but not `anon`; `create_sarah_action_run(uuid,text,text,text,jsonb,text,boolean)` is executable by `authenticated` but not `anon`. These are effective-grant observations only, not proof of body-level authorization or complete behavior. The six archived payloads must not be blindly replayed: later migrations include redefinitions and ACL transitions, so the final ordered state—not an isolated historical migration—must be certified.

**Expanded live verification of the archived security payloads:** parsing the six archived SQL payloads identifies 13 unique affected RPC names. A read-only catalog check confirms all 13 currently exist as SECURITY DEFINER functions, all 13 have function-level search_path settings, and none is executable by anon. Nine are executable by authenticated; four are service_role-only (provision_sso_user, reset_auth_rate_limit, resolve_incident and run_report). This confirms the key functions and current broad ACL boundaries are present in the live database. It does not prove the current bodies are semantically equivalent to the archived payloads, nor that a clean database recreates them; those remain separate checks.

**Remaining release blocker:** a provenance marker only checks that selected objects exist; it does not recreate the historical function bodies or ACL changes on a clean database. The migration chain must be evaluated to determine whether later migrations independently recreate every required security contract. Until that is proven by a fresh-database schema/ACL/function-definition comparison, clean-install equivalence is **not certified**. Do not replace markers with historical executable SQL blindly: doing so could replay overlapping privilege changes or function definitions in a new baseline. First produce a dependency/order-aware diff and test it on a disposable database.

### SECURITY DEFINER inventory parser correction

The previous generator only recognised CREATE OR REPLACE FUNCTION and inspected the option tail after the dollar-quoted body. PostgreSQL also accepts CREATE FUNCTION, and function options such as SECURITY DEFINER and SET search_path may appear before AS. The previous parser could therefore omit valid definitions and misclassify valid function options.

The generator has been corrected to recognise both creation forms, collect options from both sides of the body, preserve overloads by schema/name/argument declaration, and handle nested parentheses/quoted defaults in the argument list. Focused regression tests now cover both option placements and non-public schema exclusion.

The generator now scans both the 484 runnable migration files and the 127 exact archived ledger payloads, strips the archival-only header, sorts by applied version, and lets the exact ledger payload override a mutable same-version source file. It labels archive-derived definitions separately and never places archive files in the runnable migration directory. A branch-targeted workflow now runs the generator and uploads the resulting inventory as an artifact. The previous generated values (417 scanned / 271 SECURITY DEFINER) remain stale; the new artifact count is pending the exact-head run. The live catalog remains **665 public functions / 563 SECURITY DEFINER functions**. Any remaining difference must be reconciled by exact signature and source provenance—not inferred from aggregate counts.

**Consequence:** no migration replay, migration repair, permission sweep, or production schema change is part of this work. The audit remains read-only.

## 3. Anonymous SECURITY DEFINER inventory

The 14 anonymous-callable functions observed are:

| Function | Intended public contract to verify |
|---|---|
| `accept_portal_invitation(text)` | Redeem a sufficiently strong, unexpired invitation token |
| `convert_currency(numeric,text,text)` | Public currency conversion using available rates |
| `decline_signature(text)` | Token-authorized signer decline |
| `get_enabled_sso_providers(text)` | Return enabled provider names/labels for a business slug only |
| `get_exchange_rate(text,text)` | Public exchange-rate lookup |
| `get_pricing_tiers()` | Public sellable pricing catalogue |
| `get_public_country_options()` | Public active country/localization options |
| `get_public_regional_pricing(text,text)` | Public regional price catalogue |
| `get_quote_by_token(text)` | Return a limited quote view for a strong access token |
| `get_signature_request_by_token(text)` | Return signer/request data for a strong signing token |
| `mark_signature_viewed(text)` | Token-authorized view acknowledgement |
| `record_signature(text,text,inet,text)` | Token-authorized signature submission |
| `respond_to_quote(text,boolean)` | Token-authorized quote acceptance/rejection |
| `verify_portal_session(text)` | Verify a valid, unexpired portal session token |

Initial definition inspection found explicit token-length/expiry/state checks on the token-backed flows, and constrained public fields on SSO lookup. This is a source review, not a complete adversarial test. Each public function must have a dedicated negative test for null, malformed, expired, replayed and unauthorized tokens as applicable. Public catalogue functions must be tested for data minimization.

**Do not revoke these 14 as a batch.** Confirm frontend/edge call sites and contract tests first. The advisor reports exposure class (anon can execute SECURITY DEFINER), not proof that every function is unsafe.

## 4. Authenticated SECURITY DEFINER findings

The 323 authenticated-callable functions are not automatically vulnerabilities. SECURITY DEFINER is appropriate for narrowly scoped, server-checked business operations that need controlled access to protected tables. The correct review unit is each function signature and its implementation, not the function name alone.

For every function, record:

1. Exact signature and live definition.
2. Effective EXECUTE grants for PUBLIC, anon, authenticated and service_role.
3. Whether it is exposed through PostgREST.
4. Caller identity and active membership validation.
5. Business/tenant ownership resolution performed server-side.
6. Role/permission validation for the requested action.
7. Explicit function-level search_path.
8. Input bounds, null handling, replay/idempotency and concurrency behaviour.
9. Whether its output contains only fields needed by the caller.
10. Anonymous, wrong-tenant, wrong-role, removed-member and forged-identity negative tests.

Never accept a client-supplied `p_user_id`, `p_staff_id` or `p_business_id` as authorization by itself. Resolve and validate identity and membership in the function.

## 5. RLS-enabled tables with no policy

The advisor's RLS-enabled/no-policy finding must be reconciled with explicit table privileges and intended service-only access. An empty policy set can be the correct deny-all posture for internal audit/rate-limit tables, provided anon/authenticated lack direct table privileges and approved server functions are the only access path.

The known `security_audit_log` design intentionally revokes direct client access; `my_security_events(integer)` exposes only rows where `user_id = auth.uid()`. A live catalog query confirmed the table has RLS enabled, zero policies, and no direct SELECT/INSERT/UPDATE/DELETE privileges for either `anon` or `authenticated`. This is the expected deny-all posture; do not add a broad client SELECT policy. The scoped RPC still requires behavioural tests for own-account-only results and invalid/anonymous callers.

## 6. Free-plan password protection

Supabase-native leaked-password protection is currently disabled. Do not upgrade the plan to enable it. Retain the existing application-level HIBP k-anonymity control as the compensating control, subject to proof of:

- breached password rejection;
- only a short hash prefix being sent to the breach lookup provider;
- no raw password or full password hash leaving the client/server boundary;
- timeout, network failure and provider outage handling;
- fail-closed behaviour for signup/password changes where the check is mandatory;
- regression coverage for normal passwords and false positives.

If the existing implementation cannot prove these properties, repair it using the existing free stack before considering any vendor change.

## 7. Immediate work order

| Order | Work | Required proof |
|---:|---|---|
| 1 | Export a complete live function/grant/search_path inventory, keyed by exact signature | Reproducible catalog query and checked-in machine-readable evidence |
| 2 | Map the 14 anon functions to real call sites and public contracts | Call-site map plus positive/negative tests |
| 3 | Prioritize authenticated RPCs by sensitive writes, tenant data, identity parameters and broad output | P0/P1/P2 attack matrix |
| 4 | Add tests for cross-tenant, wrong-role, removed-member, forged user/staff IDs and replay | Exact-SHA database test evidence |
| 5 | Verify effective RLS and table grants, including views and storage | No unintended direct client access |
| 6 | Prove HIBP k-anonymity compensating control | Automated tests for privacy, rejection and outage behaviour |
| 7 | Update the launch audit only to consume reproducible evidence | No environment flag may convert WARN to PASS without a verified evidence producer |

## 8. Guardrails

- No production SQL writes or migrations as part of this audit.
- No blanket `REVOKE EXECUTE` on SECURITY DEFINER functions.
- No blanket RLS policies.
- No disabling or weakening of tenant isolation.
- No paid Supabase plan, third-party security service or paid specialist assumed.
- Any eventual database migration must be tested on a disposable database and reviewed for migration-chain compatibility before a separately approved production application.
- A live catalog observation is not the same as migration replay, adversarial verification, integration or certification.

## 9. Current status

- Read-only project/schema/advisor inspection: **completed**.
- Live SECURITY DEFINER aggregate: **completed**.
- Anonymous RPC definitions: **initially inspected**.
- Full 323-function review: **not yet complete**.
- Cross-tenant/role adversarial coverage for all sensitive RPCs: **not yet complete**.
- HIBP compensating-control proof: **not yet complete**.
- Production database changes: **none**.


### Anonymous RPC review — privacy finding requiring remediation

A read-only definition review of the 14 anon-executable SECURITY DEFINER RPCs identified a privacy concern in `get_signature_request_by_token(text)`.

The function validates a token of at least 32 characters and checks that the associated request is not expired. However, its response includes the current signer's name/email and signature image URL **and** an `all_signers` array containing every signer's name, email, status, timestamps and IDs. A token issued to one signer therefore discloses other signers' personal data and signing activity. This is more data than is clearly necessary for an individual signer to complete their own signing step.

**Disposition: remediation implemented in the candidate branch; runtime verification remains open.** Added `supabase/migrations/20261227070000_signature_signer_data_minimization.sql`. The token holder retains their own signer details and required request/document metadata. The progress roster now returns only `order_index` and `status` for each signer; it no longer returns other signers' names, email addresses, IDs, timestamps or signature-image URLs. The UI only uses the roster to count remaining signers, so the reduced contract preserves that behavior. EXECUTE remains explicitly granted to the intended bearer-token roles; no broader grant was introduced.

Regression coverage added:
- Frontend contract test checks the new migration excludes other-signer personal fields.
- Disposable-database SQL test checks that the roster still includes both signers' progress states, contains no other-signer identifiers or personal data, and preserves the token holder's own email.

**Not yet verified:** these tests have been added but have not yet completed in CI or against a disposable database. A branch-targeted `Schema Drift Check` workflow has now been enabled for this audit branch; it applies the full candidate migration chain, runs the signature expiry/privacy SQL regression, and runs both new Python reconciliation/parser test files. Run `52068675482` passed the full candidate migration chain and all SQL database security suites, including the signature-token expiry/cross-signer privacy regression. Its Python inventory tests exposed a fixture-only newline escaping error in the archive-header test; the fixture now writes actual newlines. Latest exact-head run `52068891743` is queued and will rerun the full chain, SQL tests, Python tests and archive-aware inventory generation; no full pass is claimed yet. Do not treat the issue as closed until the run completes successfully and the ordered migration chain is validated.
- Signer A's token cannot retrieve Signer B's email or signature image URL.
- A token for a different request returns not-found and cannot mutate either request.
- Expired request and completed/declined signer states reveal no document or personal data.
- Valid signer can still retrieve required document metadata and complete the intended signing flow.
- Parallel and sequential signing behavior remains correct; duplicate signing remains rejected.
- No test uses real customer/signer data.

Other anonymous RPC definitions reviewed in this pass enforce token length and state/expiry checks for their token-based mutations/lookups, or return public catalogue/rate data. This source review is not a substitute for negative behavioral tests. The remaining 21 empty-search-path SECURITY DEFINER functions have 3 body-level checks completed and 18 still requiring complete source review; the SQL catalog query's heuristic output is not accepted as proof of safe qualification.
