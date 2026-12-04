# DOMAIN: PAYMENTS

**Purpose:** Plan → Price → Entitlements → Checkout → Payment → Subscription →
Access — one consistent path for every published plan; the browser NEVER decides
payment success.

**Entities:** pricing_tiers (single source of truth), payment_transactions (the ONLY
payment state — ledger), payment_webhook_events (idempotency),
business_subscriptions (price_locked), business_entitlements (synced by trigger).

**States:** payment ledger pending → processing → success/failed; success → refunded
(trigger-enforced — invalid transitions rejected). Subscription trialing → active →
past_due → cancelled (cancel_at_period_end).

**User flows:** /upgrade (self-service checkout for ALL published plans — Scale
included; only genuinely custom enterprise is contact-based) → subscription-management
createCheckout (owner/admin gate; server-side price; pending ledger row; 10-min
idempotent reuse) → Paystack → paystack-webhook settles → entitlements unlock →
receipt email queued.

**Payment-return contract (single destination):** Every hosted payment return lands
on `/app/subscription` — Paystack as `/app/subscription?reference=<REFERENCE>` and
Paddle as `/app/subscription?provider=paddle&reference=<REFERENCE>`. Paystack appends
its transaction reference to the configured callback URL; Avenize then extracts the
reference and calls the provider verification Edge Function. A callback/redirect is
never treated as proof of payment. The authenticated ledger and provider verification
remain authoritative. Native checkout preserves the same contract through the
`nativeReturn=1` browser handoff and the `com.avenize.app://checkout/return` deep link.
The marketing homepage is only a compatibility bridge for stray provider returns;
it grants nothing and immediately forwards the opaque reference to the authenticated
subscription surface. Manual bank-transfer rail remains as fallback.

**Permissions:** checkout owner/admin; verify membership-gated; webhook is
HMAC-authenticated (no platform JWT); ledger writes only via the webhook path.

**Database:** 20260822150000 (ledger), 20260821170000 (subscription→entitlement
sync), 20260822125000 (manual rail), 20260818200000 (pricing_tiers).

**APIs/edge fns:** subscription-management (Paystack createCheckout/cancel),
paystack-webhook (HMAC-SHA512 → idempotency → provider re-verify → settle),
paystack-verify, paddle-checkout (server-created Paddle transaction with fixed
catalog price), paddle-webhook (Paddle-Signature HMAC-SHA256 → idempotency → settle
→ subscription/entitlement sync). Paddle API keys and webhook secrets remain
server-only; Paddle.js uses only the public client token.

**Events:** checkout.started/failed, subscription.cancel (platform bus);
payment.success/failed triggers queue receipt/failed emails.

**Notifications:** payment receipt + payment-failed emails via the Resend subsystem
(event-driven — email failure never breaks settlement).

**Analytics:** billing_activity (Riverways); demand/attribution chain reaches paid
invoices.

**AI interaction:** plan recommendation (recommend_plan — minimum tier usage
justifies; anti-gouging); trial_assistance.

**Failure states:** unsigned webhook → 401 (live-verified); provider mismatch →
ledger untouched; verify-before-webhook → honest "pending" (webhook will settle);
no unintended free trials (trial comes only from business_entitlements.trial_ends_at
server-side trigger).

**Recovery:** failed payment → new checkout (new pending row); stuck processing →
webhook or verify reconciles; refund path success → refunded.

**Security:** threat model §13–14. Server-side price, HMAC, re-verify, idempotency.

**Accessibility:** checkout states announced; currency formatted accessibly.

**Performance:** checkout is one edge call; verify is a single read.

**Tests:** paymentsCore vitest suite; email subsystem suite; (live) plan ×
billing-cycle smoke matrix — pending secrets.

**Definition of Done:** every published plan purchasable end-to-end; entitlements
unlock only from settled ledger state; verified by e2e-production.sh on production.

## Tenant and billing authorization

Every checkout, subscription-status and cancellation request must include the explicit `business_id` for the selected workspace. `subscription-management` and `paddle-checkout` verify the authenticated user's active `staff` membership using both `user_id` and that exact `business_id`; only `owner` and `admin` roles may manage billing. Do not select an arbitrary membership with `LIMIT 1`, because a user may belong to multiple businesses.

Paystack and Paddle return-verification endpoints derive the business from the server-side payment ledger and require an active owner/admin membership in that same business. The browser cannot choose a different business after the provider reference has been issued.

## Production E2E safety

- `scripts/payment-production-proof.mjs` requires an explicit `E2E_EMAIL`, `E2E_PASSWORD` and `PRODUCTION_E2E_BUSINESS_ID`; it never creates a disposable production user. The selected account must be an active owner/admin of that exact business.
- `scripts/e2e-production.sh` also requires `PRODUCTION_E2E_BUSINESS_ID` for an existing account. Creating a temporary confirmed account/workspace requires the explicit `PRODUCTION_E2E_ALLOW_TEMPORARY_DATA=1` opt-in and service-role cleanup credentials.
- Cleanup for an existing E2E workspace deletes only test records created during that run and pending checkout rows. It never deletes the existing business or a successful payment ledger entry. Disposable mode deletes only the workspace created by that run and its temporary user.
- Do not run these scripts against a customer workspace. Use a dedicated production E2E business and account, and complete any real payment only when the operator explicitly intends to create a real transaction.
