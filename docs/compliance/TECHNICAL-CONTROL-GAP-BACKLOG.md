# Technical Control Gap Backlog

**Status:** engineering assessment backlog; not a certification finding, penetration-test report, or proof of a live production vulnerability.  
**Assessment basis:** repository source on `compliance/global-assurance-foundation-20261226`, inspected 2026-12-26.  
**Production status:** not verified. Migration presence does not prove that a migration ran, that live objects match it, or that a control is effective.

## 1. Purpose and operating rule

Turn repository-level security and privacy signals into reproducible, exact-SHA engineering work. Do not close an item because a migration or policy exists. Close only after:
1. the target schema and runtime version are identified;
2. the control's intended authorization rule is documented;
3. adversarial tests pass against the exact candidate build and a representative database;
4. negative cases prove denial and positive cases prove legitimate access;
5. logs/evidence are retained with timestamp, environment, commit, migration ledger, test identity class and result;
6. an independent reviewer checks the evidence.

No production database changes, customer-data changes, secret exposure, payment operations, DNS changes, or production release are authorized by this backlog.

## 2. Prioritized backlog

| ID | Priority | Area | Repository evidence | Required action / closure evidence |
|---|---|---|---|---|
| TCG-001 | P0 | SECURITY DEFINER RPC authorization | `supabase/security/SECURITY_DEFINER_INVENTORY.md` reports 417 latest-definition functions scanned, 271 SECURITY DEFINER, 271 flagged, including 77 `BIZID_UNGUARDED`. `RPC_ATTACK_MATRIX.md` marks numerous business-ID RPCs as lacking caller guards. These are generated inventory signals, not individually confirmed exploitable findings. | Regenerate inventory at candidate SHA; reconcile each flagged function with its latest migration definition and effective EXECUTE grants; classify public/token-gated/internal functions; adversarially test anonymous, wrong tenant, sibling tenant, wrong role, removed member, forged actor IDs, replay and null/extreme inputs. Revoke excess grants or add server-derived caller/tenant/role guards. Require zero unexplained P0 and documented disposition for every remaining flag. |
| TCG-002 | P0 | Cross-tenant row-level security | Migration history includes multiple RLS repair/closure migrations, including `20260924225836_close_rls_policyless_tables.sql` and `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql`. The latter documents prior deny-all tables and a former owner-rights view bypass. | Build a live catalog inventory of every exposed table/view, RLS enabled/forced state, policies, grants, view security mode and function-mediated access. Test tenant A/B isolation for SELECT/INSERT/UPDATE/DELETE and all relevant views/RPCs. Verify no direct table access bypasses business membership. Do not assume historical defects remain or are fixed until tested. |
| TCG-003 | P0 | Private object storage boundaries | `20260914175438_20260914190000_harden_storage_object_boundaries.sql` defines business-path document policies and user-path avatar policies. `20260929080000_full_data_export_closeout.sql` defines private export bucket and user-folder policies. | Enumerate all buckets, public flags, object policies and application upload/download paths. Test cross-business document read/write/delete, avatar ownership, export ownership, path traversal/alternate path casing and signed URL expiry. Confirm storage object paths actually follow the policy's expected tenant/user prefix. |
| TCG-004 | P1 | Account deletion execution and lifecycle | `20260917090000_account_deletion_requests.sql` models deletion as an auditable request; `supabase/functions/process-account-deletions/index.ts` uses service-role auth deletion and finalization RPCs. | Verify request authentication, duplicate/idempotent requests, last-owner/business continuity, legal holds, retries, partial failure after auth deletion, downstream data disposition, evidence retention and user-facing status. Prove processor invocation is restricted to the intended scheduler/service identity and secret is not logged. Exercise failure/replay in non-production. |
| TCG-005 | P1 | Retention and legal-hold enforcement | `20260929082800_organization_retention_legal_hold_controls.sql` creates retention policy, legal hold and processing-run tables; `20260929084000_privacy_retention_rls_write_hardening.sql` adds write policies. The policy defaults include `processing_enabled=false`. | Confirm effective policies, role authority and append-only/audit expectations. Verify legal holds prevent deletion for matching organization/business/user/data-domain scope; prove release requires authorized actor and preserves history. Confirm retention jobs are disabled until policy/legal basis and schedules are approved. |
| TCG-006 | P1 | Data export authorization and completeness | `supabase/functions/export-business-data/index.ts` resolves caller identity with the supplied JWT, obtains memberships and uses a service-role client for authorized reads; `20260929080000_full_data_export_closeout.sql` creates export bucket policies and table-discovery RPC. | Test multi-business user selection, wrong-tenant IDs, removed membership, role restrictions, export scope completeness, excluded sensitive tables, pagination, size limits, expiry, download authorization, cleanup and audit trail. Validate export against a known synthetic tenant dataset and independent expected manifest. |
| TCG-007 | P1 | SECURITY DEFINER search paths and grants | The generated inventory flags missing/unsafe `search_path` on SECURITY DEFINER functions, alongside caller-guard flags. | For each latest function definition, pin a safe search_path or schema-qualify all references; inspect overloads and default PUBLIC/anon/authenticated grants. Confirm the effective grants from the database catalog, not only migration text. Test shadow-object/search-path attacks in an isolated database. |
| TCG-008 | P1 | Migration chain / production drift | Repository history contains hundreds of migration files, legacy numeric migrations, timestamped migrations and long `zz...` closure migrations. Prior project records already identify repository/production ledger drift. | Reconcile exact deployed migration ledger to repository files and actual catalog state. Identify missing, duplicate, reordered, edited-after-apply, and live-only objects. Produce a non-destructive reconciliation report before proposing any repair. Never bulk-replay the chain. |
| TCG-009 | P1 | Evidence freshness and reproducibility | Security inventories are labelled generated, but their generator commit/runtime provenance is not embedded in the excerpt inspected. | Regenerate at the candidate SHA using pinned scripts/tool versions; record command, environment, date, commit, input schema/migration ledger and output hashes. Mark old reports historical until refreshed. |
| TCG-010 | P2 | Privacy rights and lifecycle UX | Deletion and export backend flows exist in source, but source presence alone does not establish deployed UX, end-to-end completion, lawful retention or response-time compliance. | Test access/export/deletion/correction workflows end-to-end with synthetic subjects; verify notices, identity verification, acknowledgement, exception handling, response deadlines, escalation and auditable completion. Counsel must validate jurisdiction-specific timelines and exceptions. |

## 3. Required tenant-isolation test matrix

Run against a disposable, production-like environment with synthetic data only. Use two unrelated businesses and distinct users; do not use real customer data.

| Actor / request | Expected result |
|---|---|
| Anonymous caller reads tenant A record | Denied |
| Tenant A member reads tenant A record within role permissions | Allowed |
| Tenant A member reads tenant B record by direct table/API query | Denied |
| Tenant A member submits tenant B business ID to RPC | Denied; tenant is derived/validated server-side |
| Tenant A member mutates tenant B record by changing payload business ID | Denied |
| Removed tenant A member reuses an old session | Denied after revocation/session policy takes effect |
| Ordinary member invokes owner/admin-only operation | Denied |
| User belongs to A and B, requests export for A | Only A data included |
| User belongs to A and B, requests export for unrelated C | Denied |
| Tenant A requests B's storage object or signed URL | Denied |
| Caller changes object path prefix to another tenant/user | Denied |
| Public/anon caller executes internal SECURITY DEFINER RPC | Denied unless explicitly documented as public/token-gated |
| Duplicate/replayed sensitive mutation | Idempotent or safely rejected; no duplicate financial/privacy side effects |

Every test must include both the expected denial and a positive control proving the legitimate actor can still complete the intended action.

## 4. Privacy lifecycle test matrix

- Export: prove the requester is authenticated, the target business is an active membership, all in-scope data is enumerated, exclusions are justified, and the artifact is private and retrievable only by the authorized requester.
- Deletion: prove the request is recorded, legal/business retention exceptions are surfaced honestly, the processor is restricted, partial failures are recoverable, and the final status matches the actual outcome.
- Retention: prove no automatic deletion occurs while processing is disabled; when enabled in a test environment, verify exact retention cutoffs, legal-hold precedence, audit trail and recoverable failure handling.
- Legal hold: test organization, business, user and data-domain scopes; unauthorized placement/release; release history; overlapping holds; and race conditions with scheduled deletion.
- Rights request: validate identity verification, acknowledgement, deadline tracking, exception reasons, human escalation and completion evidence for each applicable jurisdiction.

## 5. Evidence requirements

For every test run, retain:
- candidate Git commit SHA and deployed build identifier;
- database project/environment identifier without secrets;
- migration ledger snapshot and relevant catalog query outputs;
- test script version/hash and sanitized test identities;
- UTC start/end times and test results;
- relevant application/database/storage logs with personal data and secrets redacted;
- reviewer and remediation references;
- explicit status: `not run`, `failed`, `passed in test environment`, or `independently verified`.

A successful test run in a test environment is not production assurance. A source-code scan is not proof of runtime security. A migration file is not proof of deployment.

## 6. Immediate next sequence

1. Refresh generated RPC and SECURITY DEFINER inventories at the exact candidate SHA.
2. Reconcile the highest-risk RPCs against the latest function definitions and effective grants.
3. Produce a table/view/storage catalog audit from a read-only database connection or a sanitized schema export.
4. Implement adversarial tenant-isolation tests in CI against a disposable database.
5. Re-run deletion/export/retention workflows with synthetic identities and failure injection.
6. Update the evidence register only with dated, reproducible results.

## 7. Current assessment

**No item in this backlog is certified closed.** The repository contains substantial security and privacy remediation work, but the generated RPC inventory still presents a broad review queue and the live database, effective grants, active storage configuration, deployed Edge Function versions and end-to-end outcomes have not been independently verified in this assessment.
