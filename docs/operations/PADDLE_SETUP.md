# Paddle international billing setup

Avenize uses Paddle only for international USD subscriptions. Nigeria/NGN remains on Paystack.

## Server secrets — Supabase Edge Functions

Set these in the Supabase production project:

- `PADDLE_ENVIRONMENT=live`
- `PADDLE_API_KEY` — Paddle live API key with transaction write permission
- `PADDLE_WEBHOOK_SECRET` — secret generated for the Paddle notification destination
- `PADDLE_PRICE_STARTER_MONTHLY`
- `PADDLE_PRICE_STARTER_YEARLY`
- `PADDLE_PRICE_TEAM_MONTHLY`
- `PADDLE_PRICE_TEAM_YEARLY`
- `PADDLE_PRICE_BUSINESS_MONTHLY`
- `PADDLE_PRICE_BUSINESS_YEARLY`
- `PADDLE_PRICE_PRO_MONTHLY`
- `PADDLE_PRICE_PRO_YEARLY`
- `PADDLE_PRICE_SCALE_MONTHLY`
- `PADDLE_PRICE_SCALE_YEARLY`

The price IDs must point to the published Paddle catalog prices for the corresponding Avenize plan and billing interval.

## Public frontend environment

Set:

- `VITE_PADDLE_CLIENT_TOKEN` — Paddle live client-side token
- `VITE_PADDLE_ENVIRONMENT=live`

The client-side token is public by design. Never put the Paddle API key or webhook secret in `VITE_*` variables.

## Paddle notification destination

Create a webhook/notification destination pointing to:

`https://kgsgqvatyleetyquffya.supabase.co/functions/v1/paddle-webhook`

Subscribe at minimum to:

- `transaction.completed`
- `subscription.created`
- `subscription.updated`
- `subscription.activated`
- `subscription.canceled`

Paddle signatures are verified from the raw request body using the destination secret before any payment or entitlement mutation.

## Checkout contract

`/pricing?currency=USD` → `/upgrade` → authenticated `paddle-checkout` → server-created Paddle transaction → Paddle.js overlay → return to `/app/subscription?provider=paddle&reference=...` → `paddle-verify` reads the server ledger/provider state → Paddle webhook → `payment_transactions` → `business_subscriptions` → entitlement trigger.

The browser never supplies the payable amount and never grants access.

## Sandbox

Use a separate Paddle sandbox account, sandbox API key, sandbox client token, sandbox price IDs, and sandbox notification destination. Set `PADDLE_ENVIRONMENT=sandbox` and `VITE_PADDLE_ENVIRONMENT=sandbox` only for testing.

Do not mix sandbox and live credentials or catalog IDs.

## Return verification

`paddle-verify` is an authenticated browser-return status endpoint. It never grants entitlement from the browser. The Paddle webhook remains authoritative for settlement and subscription activation; the return endpoint only reports `success`, `processing`, or `failed` from the server ledger and provider transaction state.
