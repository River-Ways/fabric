# Clean-install public RPC reconciliation

## Purpose

Restore three public RPC contracts that are present in the live Supabase catalogue and recovered from exact applied-ledger payloads, but are missing or stale in the runnable migration chain:

- `get_public_country_options()`
- `get_public_regional_pricing(text,text)`
- `verify_portal_session(text)`

## Source and safety

- Regional schema and context foundation: ledger `20260915232948`, archived at `docs/security/migration-ledger-archive/20260915232948_business_os_localization_regional_context.sql.txt`.
- Business/billing country resolver: ledger `20260915233003`, archived at `docs/security/migration-ledger-archive/20260915233003_business_os_localization_security_and_billing_resolution.sql.txt`.
- Localized pricing seed and context RPC: ledger `20260915233205`, archived at `docs/security/migration-ledger-archive/20260915233205_business_os_localized_pricing_resolution.sql.txt`.
- Lifecycle and regional context APIs: ledger `20260915234524`, archived at `docs/security/migration-ledger-archive/20260915234524_20260916000300_harden_lifecycle_and_regional_context.sql.txt`.
- Public pricing RPCs: ledger `20260915234628`, archived at `docs/security/migration-ledger-archive/20260915234628_20260916000400_public_regional_pricing_contract.sql.txt`.
- User-confirmed vs inferred country persistence: ledger `20260916101341`, archived at `docs/security/migration-ledger-archive/20260916101341_regional_detection_signal_persistence.sql.txt`.
- Business RPC invoker-mode and context-pricing guard: ledger `20260916165144`, archived at `docs/security/migration-ledger-archive/20260916165144_security_harden_remaining_business_sql_rpcs_20260916_v2.sql.txt`.
- Portal-session hardening: ledger `20260913015842`, archived at `docs/security/migration-ledger-archive/20260913015842_harden_public_bearer_token_boundaries.sql.txt`.
- Universal lifecycle tables and state-transition RPCs: ledger `20260915233113`, archived at `docs/security/migration-ledger-archive/20260915233113_business_os_universal_lifecycle_protocol.sql.txt`.
- Attendance lifecycle bridge: ledger `20260915234713`, archived at `docs/security/migration-ledger-archive/20260915234713_20260916000500_attendance_lifecycle_bridge.sql.txt`.
- Time-entry lifecycle bridge: ledger `20260916002456`, archived at `docs/security/migration-ledger-archive/20260916002456_time_tracking_lifecycle_bridge.sql.txt`.
- Meeting/task event bridges: ledger `20260916002604`, archived at `docs/security/migration-ledger-archive/20260916002604_work_event_lifecycle_bridges.sql.txt`.
- INSERT/UPDATE-safe meeting/task trigger corrections: ledger `20260916002816`, archived at `docs/security/migration-ledger-archive/20260916002816_work_event_lifecycle_trigger_safety.sql.txt`.
- The archive files remain immutable evidence. Do not move them into `supabase/migrations`, rename them, or replay them.
- A new forward migration must be generated with `supabase migration new` and contain only the three required function contracts plus explicit, least-privilege execute grants.
- The migration is a candidate only. Validate the full clean-install chain and adversarial tests in disposable CI. Do not apply it to production as part of this work.

## Required contract

1. Country options return only active country code, country name and currency code.
2. Regional pricing accepts only `monthly` or `yearly`, falls back to Nigeria for unknown/inactive country codes, and returns only plan code, currency, amount-minor and tax-inclusive fields.
3. Portal session verification rejects null/short tokens, updates activity only for a live token, and returns a session only when its invitation is accepted and unexpired.
4. All three functions use a fixed function-level `search_path`, schema-qualify application objects, revoke default PUBLIC execute, and grant only the intended anon/authenticated (plus service_role where already part of the established portal contract) callers.

## Validation

- Full migration application on a disposable PostgreSQL database.
- Positive country-options and regional-pricing response-shape checks.
- Positive accepted portal-session control, plus expired-session and pending-invitation denials.
- Anonymous short/invalid-token denial.
- Exact function-level search_path and effective-grant checks.
- No production migration, grant/revoke, DNS, deployment or customer-data change.
