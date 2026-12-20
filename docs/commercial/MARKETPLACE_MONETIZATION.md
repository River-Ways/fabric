# Avenize Commercial Monetization Foundation

## Objective

Avenize is priced around business value rather than commodity CRM seat pricing.

The core Avenize plans remain the primary Business OS subscription. Premium intelligence and marketplace capabilities are modeled as independently configurable commercial products so pricing can expand without redesigning the entitlement system.

## Initial international price anchors

| Product | Monthly | Yearly | Future anchor |
|---|---:|---:|---:|
| Marketplace Access | $149 | $1,490 | $199 / $1,990 |
| Marketplace Pro | $399 | $3,990 | $499 / $4,990 |
| Avenize Pulse | $149 | $1,490 | $199 / $1,990 |
| Country-to-Country Intelligence | $99 one-time | — | $149 |

These are commercial anchors, not permanent prices. The price book supports future increases, regional price books, price locking and provider-specific mappings without code changes.

## Marketplace monetization

Marketplace revenue is designed as:

1. recurring access subscription;
2. higher-value Pro access;
3. transaction fees once transaction rails are production-ready.

Transaction fee schedules are stored but inactive by default. Avenize must not charge a transaction fee until the provider, payment, reconciliation, refund and dispute lifecycle is production-verified.

## Launch gate

The commercial entitlement and pricing foundation exists, but the public two-sided marketplace is not yet implemented. The current Vendors and Vendor Portal screens manage a business's own suppliers, partners and contractors; they are not public buyer/seller listings.

Marketplace launch remains blocked until listing ownership, verification, moderation, buyer enquiries, seller responses, transaction records, payment reconciliation, refunds and dispute handling are implemented and independently tested.

The commercial foundation remains hidden:

- `marketplace_enabled` is OFF globally;
- access requires an active paid `business_product_entitlements` record;
- access is additionally controlled by the feature flag;
- the database gate is fail-closed;
- pricing is server-owned;
- client code cannot grant access.

## Commercial rule

Do not hard-code $99/$149/$399 in application logic. Prices belong in `commercial_prices`.

Regional/local-currency prices should be added as approved price books rather than silently converted in the browser.
