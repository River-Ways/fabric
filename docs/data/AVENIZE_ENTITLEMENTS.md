# AVENIZE ENTITLEMENTS

**Version:** 2.0 (2026-09-24)

Avenize has one canonical commercial vocabulary and one server-side authorization
boundary. Client feature helpers are compatibility adapters; they are not an
authorization authority.

## Canonical plans

| Tier | Code | Public name |
|---:|---|---|
| 0 | `free` | Free |
| 1 | `starter` | Starter |
| 2 | `team` | Team |
| 3 | `business` | Business |
| 4 | `pro` | Pro |
| 5 | `scale` | Scale |

`professional`, `growth`, and `enterprise` are retired plan names. Existing
records are normalized by migration and the database constraint rejects them
after migration. Client code may recognize them only as read-only compatibility
aliases while old sessions drain.

## Authorization layers

A module renders only when both conditions are true:

- **entitled** — `module_plan_tiers.min_plan_tier` is satisfied by the
  canonical plan tier.
- **ready** — `module_status.ready` is true and the module has been
  production-verified.

The authoritative database APIs are:

- `can_access_module(p_business_id, p_module_key)`
- `list_accessible_modules(p_business_id)`

Unknown modules fail closed. Workspace selection can remove a module from the
client UI but can never grant access.

## Client compatibility

`src/lib/useEntitlement.ts` exposes only the six canonical `PlanKey` values.
Legacy plan strings are normalized to their canonical equivalent and never
returned as the UI plan value.

Do not add plan-name checks to page components. New module gates must use the
server-side module authorization contract.

## Commercial authority

- `pricing_tiers` is the pricing source of truth.
- Checkout must resolve price server-side.
- Subscription activation synchronizes `business_entitlements`.
- Entitlement grants must follow the canonical plan vocabulary.
- Payment success is not considered production-closed until the provider
  transaction, webhook/idempotency record, subscription, entitlement, and
  analytics chain are verified end-to-end.

## Rules

1. New module → register in `module_plan_tiers` and `module_status`.
2. New module starts `ready=false` until production evidence exists.
3. Never hardcode a price in a page or client checkout request.
4. Never introduce a second plan vocabulary.
5. Never treat a client feature flag as the authorization boundary.
6. Denials must render an honest upgrade/not-ready state rather than a broken
   page.
