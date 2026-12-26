# Production RLS and public RPC exposure audit — 2026-12-25

Status: **read-only catalog audit completed; this is a dated snapshot, not a continuous monitor.**

Project reference: `kgsgqvatyleetyquffya` (the production project referenced by `LIVE_DB_APPLY_RUNBOOK.md`). All queries in this report were read-only. No policy, grant, function, table or production data was changed.

**Certification boundary:** this report is evidence for `kgsgqvatyleetyquffya` only. The release candidate and Cloudflare production build also point to that project, but the canonical production project identity has not been reconciled with the separately identified `bpxxqrrulhvvzjvndhxm` reference. Until `docs/security/PRODUCTION_SUPABASE_PROJECT_IDENTITY.md` is marked VERIFIED and all references agree, do not treat this snapshot as proof of the actual production database's security posture.

## 1. Public table controls

Catalog snapshot:

| Measure | Result |
|---|---:|
| Public tables/partitioned tables | 540 |
| Tables with RLS enabled | 540 |
| Tables with FORCE ROW LEVEL SECURITY | 104 |
| Tables with at least one RLS policy | 539 |
| RLS tables without a policy and with anon/authenticated table grants | 0 |
| Tables with any anon table privilege | 4 |

The one table with RLS enabled and no policy is `security_audit_log`. It has no SELECT/INSERT/UPDATE/DELETE privilege for either `anon` or `authenticated`; with RLS enabled and no client policy/grant, it is not client-readable or writable.

The four tables with at least one anon table privilege are `appointments`, `businesses`, `services` and `user_xp`. Their effective policies were inspected:

- `appointments`: all applicable public-role policies require `get_current_staff()`; an anonymous caller has no staff identity. RLS denies the anonymous request.
- `services`: all applicable public-role policies require `get_current_staff()`; an anonymous caller has no staff identity. RLS denies the anonymous request.
- `businesses`: SELECT/UPDATE policies require `get_current_staff()`. The catalog shows anon INSERT/DELETE grants but no corresponding INSERT/DELETE policy; RLS denies those writes.
- `user_xp`: SELECT/INSERT/UPDATE policies bind the row to `auth.uid()`; anonymous requests have no authenticated user ID.

These four grants are a residual least-privilege hardening opportunity: remove unnecessary anon table grants after confirming no public signup/onboarding path relies on them. The current policies prevent anonymous row access, but the grants should not be broader than necessary.

## 2. Public views

Eight public views were found:
- `approval_requests`
- `business_os_journey_summary`
- `business_os_journey_trends`
- `business_os_journey_weekly`
- `entity_freshness_status`
- `latest_entity_events`
- `mv_business_activity`
- `mv_staff_performance`

All eight have `security_invoker=true`; all eight grant SELECT to authenticated; none grants SELECT to anon. This ensures view access uses the invoking user's underlying table privileges/RLS rather than silently bypassing them as the view owner.

## 3. Function exposure inventory

Catalog snapshot:
- 665 functions in the public schema.
- 57 functions have EXECUTE privilege for `anon` (this count includes trigger functions).
- 409 functions have EXECUTE privilege for `authenticated`.
- Zero SECURITY DEFINER functions lack a configured `search_path`.

After excluding trigger functions, 31 ordinary RPC/helper functions are executable by anon. They fall into three intentional categories:

### Token-bound public workflows (8)

- `accept_portal_invitation(text)`
- `verify_portal_session(text)`
- `get_quote_by_token(text)`
- `respond_to_quote(text, boolean)`
- `get_signature_request_by_token(text)`
- `record_signature(text, text, inet, text)`
- `decline_signature(text)`
- `mark_signature_viewed(text)`

Inspected endpoint guards:
- Each rejects missing/short tokens (minimum 32 characters).
- Portal invitation acceptance requires pending status and a future expiry.
- Portal session verification requires a future session expiry and an accepted invitation.
- Quote retrieval rejects draft/expired links; quote response requires a sent/viewed state, an unexpired token and a non-expired quote validity date, and locks the quote row.
- Signature retrieval and mutation require a matching signer token, a non-expired request and an allowed signer/request state. Signature mutation paths use row locks and terminal-state checks.
- Portal invitation/session tokens are generated from 32 random bytes (64 hex characters); quote access tokens are generated from 24 random bytes (48 hex characters).
- Signature-token generation source was not identified in the same catalog query; the endpoints enforce the minimum length and expiry/state checks, but the token-creation path should be independently verified before treating signature-token entropy as certified.

### Public configuration and reference data (6)

- `convert_currency(numeric, text, text)`
- `get_enabled_sso_providers(text)`
- `get_exchange_rate(text, text)`
- `get_pricing_tiers()`
- `get_public_country_options()`
- `get_public_regional_pricing(text, text)`

The SSO discovery function was inspected: it returns only enabled provider identifiers and display labels for a business slug; it does not return client secrets or provider credentials. Pricing, country and exchange-rate functions return public reference data.

### SECURITY INVOKER helpers and business operations (17)

- `action_authority_rung_rank(text)`
- `action_protocol_steps()`
- `bulk_transition_operational_intelligence_cases(uuid[], text, uuid, text)`
- `calculate_level(integer)`
- `can_add_team_member(uuid)`
- `col_text(record, text)`
- `contract_normalize_args(text)`
- `create_project_from_template(uuid, uuid, text, text, uuid, date)`
- `get_mime_category(text)`
- `get_plan_features(text)`
- `market_voice_overview(uuid, integer)`
- `payment_is_e2e_test(jsonb)`
- `plan_price_cents(text, text)`
- `run_operational_intelligence_escalations()`
- `sanitize_platform_payload(jsonb)`
- `save_operational_intelligence_view(text, text, jsonb, boolean)`
- `verify_custom_domain(text)`

These are SECURITY INVOKER functions, so their table access remains subject to the caller's grants and RLS. The business-scoped operations still require dedicated authenticated/non-member tests; invoker status alone is not a substitute for functional authorization tests.


## 6. Additional authenticated SECURITY DEFINER writer finding

A follow-up body-level review of the 101 authenticated-executable SECURITY DEFINER functions with a `business_id` argument identified one material authorization gap: `public.emit_platform_activity(..., p_business_id, ...)`.

- The function is executable by `authenticated` and `service_role`, but not `anon`.
- It is SECURITY DEFINER and writes to `platform_activity_events`, whose table RLS intentionally denies direct client writes.
- Its current body derives the actor from `auth.uid()` and sanitizes payload keys, but it does **not** verify that the authenticated actor is an active member of the supplied `p_business_id`.
- A signed-in user can therefore attempt to attribute fabricated platform activity to another business, and can choose event type, result, severity and service metadata. Payload sanitization does not provide tenant authorization or event provenance.
- The frontend calls this function for global sign-in/sign-out events (without a business ID) and for business-scoped events (leads, meetings, tasks and onboarding). Edge functions also call it with the service-role client.

**Required remediation before certification:** retain service-role use for trusted server-side emitters; require active staff membership for authenticated business-scoped events; allow only the explicitly approved no-business authentication events for regular signed-in users; constrain client-supplied service/severity/event metadata; add negative tests proving a member of Business A cannot write an event attributed to Business B. This fix must be delivered as a new, correctly ordered migration after production project identity is resolved. Do not edit the historical defining migration or apply a production change while the canonical project reference remains unresolved.

## 5. Security findings and follow-up

**Verified snapshot.** All 540 public tables have RLS enabled; all 8 public views are security-invoker and not anon-readable; all SECURITY DEFINER functions have a configured search path; public token workflows have minimum-length, expiry and state checks.

**Hardening opportunity.** Remove unnecessary anon table grants from `appointments`, `businesses`, `services` and `user_xp` after confirming public signup/onboarding does not depend on them. The inspected RLS policies currently deny anonymous row access.

**Further verification required.** Verify signature-token creation entropy, complete the authenticated/non-member authorization test matrix for business-scoped invoker RPCs, and repeat this inventory after the tenant-RPC closure migrations are applied to production.

The production `link_entities` function was separately checked: EXECUTE is false for `anon` and `authenticated`, and true for `service_role`. Its live definition is SECURITY DEFINER with a pinned search path. The repository's late-order `zz*` tenant-RPC closure and internal-caller override have not been applied to production by this audit. They remain a separate release/migration gate.


## 4. Supabase security advisor snapshot

The connected Supabase security advisor also returned these warnings for the same project:
- `auth_leaked_password_protection`: disabled.
- `anon_security_definer_function_executable`: 14 functions.
- `authenticated_security_definer_function_executable`: 323 functions.

The 14 anon-executable SECURITY DEFINER functions are included in the 31-function inventory above. They are the documented token-bound portal/quote/signature workflows and public configuration/reference-data functions; their public exposure is intentional but remains dependent on token entropy, expiry, state checks and minimal response payloads.

The 323 authenticated-executable SECURITY DEFINER functions are not automatically vulnerabilities: the advisor does not inspect function-body authorization. However, they require a business-scoped authorization review and negative tests. The repository's late-order tenant-RPC guard closure is intended to enforce/check membership on business-scoped functions; it has not yet been applied to production. Do not mark tenant authorization fully certified until the closure is rehearsed, applied and the cross-tenant negative suite passes against the deployed schema.

Leaked-password protection is a separate, confirmed configuration gap. Follow `docs/operations/PRODUCTION_AUTH_SECURITY_SETUP.md` to enable it. The application already contains the Turnstile widget and passes `captchaToken` to signup, password login and password recovery, but the production sitekey, required flag and Supabase Auth secret/provider configuration are not yet verified.


## 7. Cloudflare public-probe context

A read-only Cloudflare zone-settings check for `avenize.com` returned:
- `browser_check = on`
- `security_level = essentially_off`
- `waf = off`
- `always_use_https = on`

The automated GitHub Actions HTTP probes are receiving a Cloudflare challenge. With Browser Integrity Check enabled and a non-browser Node client, this is consistent with a browser-integrity challenge rather than evidence that the public site is globally under attack mode or a custom WAF challenge. Do not disable Browser Integrity Check globally just to make CI probes green. Confirm actual human-browser and verified-search-crawler access through a real browser/security-event review before changing this control. The acquisition readiness gate remains blocked pending browser QA and real payment-lifecycle evidence.

## 6. Evidence boundaries

- The counts above are from PostgreSQL catalogs and privilege checks, not source-code assumptions.
- The report does not prove that every business operation is correctly authorized; it inventories exposure and records the functions inspected.
- No production data rows were read or modified.
- No migration, grant, policy, function or payout change was executed.
- Repeat the queries after production migration and before launch certification.
