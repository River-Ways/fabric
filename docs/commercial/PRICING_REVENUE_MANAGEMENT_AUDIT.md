# Pricing & Revenue Management — Phase 0 Code Audit

Status: Initial source audit; runtime/live verification not performed in this audit
Workstream: PRICING-GOVERNANCE-001
Baseline: main at ee853666ec98fde08273db0f83dad35f6829b227
Date: 2026-12-30

## 1. Confirmed existing foundations

The repository already contains a central Avenize pricing architecture:
- pricing_tiers is the intended authoritative plan catalogue.
- get_pricing_tiers() exposes the public catalogue.
- plan_price_cents() resolves NGN checkout prices server-side.
- plan_price_usd_cents() resolves USD checkout prices server-side.
- subscription-management uses the NGN/USD server-side resolver for Paystack NGN checkout.
- paddle-checkout reads the USD catalogue and checks configured Paddle price IDs against the catalogue amount.
- paystack-plan-catalog-sync is protected by hasPlatformAdminAuthorization and synchronizes provider plans from the central catalogue.
- founding price lock is represented by business_subscriptions.price_locked and the stored subscription amount; the commercial constitution says locked renewals must not silently reprice.

This means the new module must extend the current architecture, not replace it with another pricing database.

## 2. Existing catalogue values found in source

The migration 20260818200000_pricing_engine.sql seeds the original NGN founding values:

| Plan code | NGN monthly | NGN yearly |
|---|---:|---:|
| starter | 15,000 | 150,000 |
| team | 48,000 | 480,000 |
| business | 112,000 | 1,120,000 |
| pro | 186,000 | 1,860,000 |
| scale | 380,000 | 3,800,000 |

The international pricing migration 20260915000000_international_usd_pricing.sql seeds the original USD values:

| Plan code | USD monthly | USD yearly |
|---|---:|---:|
| starter | 19.00 | 190.00 |
| team | 59.00 | 590.00 |
| business | 149.00 | 1,490.00 |
| pro | 299.00 | 2,990.00 |
| scale | 699.00 | 6,990.00 |

These are source-code migration seed values, not confirmation of the current live database values.

## 3. Confirmed code-level issues and required reconciliation

### P0 — Commercial values are duplicated in fallback presentation

src/pages/Pricing.tsx exports FALLBACK prices for the five canonical plans. The script scripts/check_pricing_constitution.py compares those values against the initial pricing migration and other canonical plan sources.

The fallback is useful for presentation resilience, but any price change must update the source-of-truth migration/catalogue and fallback together, or eliminate price-bearing fallback values where that can be done without breaking checkout safety. The browser fallback must never become the payable amount.

### P0 — Nigeria FX conversion is not automatically enforced by the current catalogue

The code currently stores NGN and USD price values in separate catalogue columns. The checkout resolvers read their respective currency-specific amounts. The Paystack catalogue sync reads NGN founding columns for NGN and USD columns for USD.

Therefore, the agreed ₦1,500/USD policy is not implemented merely by setting USD values. The NGN catalogue values must be deliberately reconciled to the approved USD reference multiplied by ₦1,500, with approved rounding, tax treatment, and effective-date behavior. Do not use browser-side FX conversion.

### P0 — USD checkout and provider catalogue are separately configured

paddle-checkout reads USD founding/future price columns and checks that the configured Paddle price ID has exactly the same amount and USD currency. Any USD catalogue change therefore requires provider price mapping reconciliation and a controlled sync/update process. Do not change the catalogue without knowing which Paddle prices are active and what existing subscriptions renew against.

### P0 — Annual prices remain unresolved

The existing yearly values are seeded as ten times monthly in both currencies. The user has not yet approved the annual .99 convention or the annual pricing strategy. Preserve current values until an explicit commercial decision is recorded. Do not automatically infer annual prices from monthly prices.

### P1 — Discounts are policy-described but not yet confirmed as an implemented governed subsystem

The Commercial Constitution specifies discount identity, eligibility, validity, stacking, duration and audit requirements. This source audit did not find a dedicated discount/coupon schema or workflow from the targeted code search. Broader migration/schema inspection is required before concluding that no equivalent implementation exists.

### P1 — Tax and display consistency require end-to-end verification

subscription-management adds 7.5% tax to NGN checkout totals. Pricing and Premium presentation also contain tax-related calculations. Verify whether displayed prices are tax-exclusive, how VAT is labelled, and that quote, checkout, provider amount, invoice, payment ledger, subscription renewal, refund, and analytics all use the same tax basis. Do not change tax behavior as part of repricing without tax review.

### P1 — Provider and currency routing needs end-to-end regression

src/lib/payments.ts routes NGN to Paystack and USD to Paddle. Premium.tsx describes this split. The NGN subscription-management path resolves the NGN amount and Paystack plan mapping; paddle-checkout validates the Paddle USD price. Regression tests must cover the complete currency/provider path for both monthly and yearly purchases.

## 4. Commercial change constraints

The current working monthly proposal is:
- Growth / canonical team: USD $59.99; NGN ₦89,985 at ₦1,500/USD.
- Business / canonical business: USD $149.99; NGN ₦224,985.
- Advanced / canonical pro: USD $299.99; NGN ₦449,985.
- Starter: USD $19.99 and NGN ₦29,985 remain provisional pending separate confirmation.
- Enterprise / canonical scale: custom terms; do not assume the existing $699/$6,990 self-service catalogue should remain or be replaced without commercial decision.

These are proposed values only. No runtime or live catalogue was changed.

Before applying approved prices:
1. confirm Starter monthly value;
2. confirm annual price points and annual discount policy;
3. confirm Enterprise/Scale self-service versus custom-sales treatment;
4. confirm whether NGN prices should be rounded to exact conversion or clean commercial amounts;
5. confirm VAT display/collection treatment with the finance/tax policy;
6. inspect active provider product/price IDs and existing locked subscription amounts;
7. calculate the effect on pending checkouts and issued quotes;
8. write migration and regression tests for catalog, fallback, provider mappings, renewals, and invoices.

## 5. Next implementation sequence

1. Inspect all pricing-related migrations after the initial pricing engine, including any corrective/forward migrations.
2. Inspect every read/write path touching pricing_tiers, Paystack mappings, Paddle price IDs, subscription amount snapshots, discounts, quotes, invoices, and refunds.
3. Query live read-only state to reconcile current schema, catalogue rows, provider mappings, deployed functions, and existing locked subscriptions. Never expose customer personal or payment data in the report.
4. Fix any existing contract drift in an isolated branch, with tests.
5. Implement internal catalogue governance around the existing pricing_tiers source.
6. Only after approval, implement approved catalogue values and synchronize provider prices under a separate controlled release.
7. Implement customer pricing management as a separate tenant-scoped product capability, registered not-ready until its RLS and full journeys are verified.

## 6. Verification status

- Source inspection: performed for the pricing engine migration, USD pricing migration, catalogue RPC migration, Pricing.tsx, Premium.tsx, payments.ts, subscription-management, paddle-checkout, Paystack catalogue sync, and pricing constitution checker.
- Automated tests: not run in this connector-only source audit.
- Isolated database migration test: not run.
- Live catalogue/provider reconciliation: not run in this audit.
- Production changes: none.
- Release status: not ready / not released.
