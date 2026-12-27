# Clean-install public RPC reconciliation

## Purpose

Restore three public RPC contracts that are present in the live Supabase catalogue and recovered from exact applied-ledger payloads, but are missing or stale in the runnable migration chain:

- `get_public_country_options()`
- `get_public_regional_pricing(text,text)`
- `verify_portal_session(text)`

## Source and safety

- Pricing definitions are recovered from ledger version `20260915234628`, archived at `docs/security/migration-ledger-archive/20260915234628_20260916000400_public_regional_pricing_contract.sql.txt`.
- Portal-session hardening is recovered from ledger version `20260913015842`, archived at `docs/security/migration-ledger-archive/20260913015842_harden_public_bearer_token_boundaries.sql.txt`.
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
