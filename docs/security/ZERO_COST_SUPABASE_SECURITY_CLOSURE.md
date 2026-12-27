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

These are current live observations at 2026-12-27 and are not migration-chain or fresh-database proof. Table RLS being enabled does not by itself prove correct policies, grants, views, storage rules or RPC authorization.


### Migration-ledger identity and reconciliation

A read-only query returned **498 applied migration-ledger rows**, latest version 20261225210000. The candidate branch contains **484 SQL migration files**, of which **321** have a 14-digit timestamp prefix.

The earlier comparison of schema_migrations.version directly against timestamp prefixes produced 432 apparent missing versions and 255 apparent unapplied files. **Those figures are withdrawn as a migration-drift finding.** The two values are not the same identifier: the live ledger stores an applied version separately from a logical name and the recorded statements array. For example, live version 20260730195832 is named fabric_layer1_core_schema; its version is not the repository filename prefix. Legacy numeric and zzz… migration filenames make filename-only matching especially unreliable.

The live ledger therefore contains the evidence needed for a proper comparison: logical name, statement count and a content fingerprint. It has 498 rows but only 494 distinct names (four logical names are duplicated), and five entries have empty statement arrays: 20260912112000, 20260912112500, 20261225190000, 20261225200000 and 20261225210000. The read-only SQL inventory now emits the available identity/fingerprint fields. Exact reconciliation must compare each recorded statement payload with repository migration contents (including normalized SQL comparison where formatting/comments differ), while handling duplicate names and empty payloads explicitly. Until that comparison is completed, **neither “432 migrations missing” nor “255 migrations unapplied” is a valid conclusion**, and no migration should be replayed or repaired based on those counts.

### SECURITY DEFINER inventory parser correction

The previous generator only recognised CREATE OR REPLACE FUNCTION and inspected the option tail after the dollar-quoted body. PostgreSQL also accepts CREATE FUNCTION, and function options such as SECURITY DEFINER and SET search_path may appear before AS. The previous parser could therefore omit valid definitions and misclassify valid function options.

The generator has been corrected to recognise both creation forms, collect options from both sides of the body, preserve overloads by schema/name/argument declaration, and handle nested parentheses/quoted defaults in the argument list. Focused regression tests now cover both option placements and non-public schema exclusion.

The generated inventory has **not yet been regenerated and compared** against the live catalog. The live catalog remains **665 public functions / 563 SECURITY DEFINER functions**. The previous generated values (417 scanned / 271 SECURITY DEFINER) are stale and must not be used as a complete inventory. After regeneration, any remaining live-vs-repository difference must be explained through exact signature and migration-content comparison—not inferred from aggregate counts.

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
