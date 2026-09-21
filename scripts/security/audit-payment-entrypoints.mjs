#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const paystackLegacy = readFileSync('supabase/functions/paystack-initialize/index.ts', 'utf8')
const subscriptionLegacy = readFileSync('supabase/functions/subscription-checkout/index.ts', 'utf8')
const canonical = readFileSync('supabase/functions/subscription-management/index.ts', 'utf8')
const webhook = readFileSync('supabase/functions/paystack-webhook/index.ts', 'utf8')
const verify = readFileSync('supabase/functions/paystack-verify/index.ts', 'utf8')
const email = readFileSync('supabase/functions/email-service/index.ts', 'utf8')
const checkoutRateLimit = readFileSync('supabase/migrations/20260914195000_harden_payment_checkout_rate_limit.sql', 'utf8')
const failures = []
// RETIRED is asserted as a marker anywhere in the file, and the retirement is
// confirmed by the 410 status plus the successor named in the response. This
// avoids coupling the gate to a particular import order or line layout.
const retired = (text, successor) =>
  /RETIRED/.test(text) && /status:\s*410/.test(text) && text.includes(successor)
if (!retired(paystackLegacy, 'subscription-management')) failures.push('paystack-initialize must remain a retired 410 endpoint')
if (!retired(subscriptionLegacy, 'subscription-management')) failures.push('subscription-checkout must remain a retired 410 endpoint')
if (!/plan_price_cents/.test(canonical) || !/VALID_PLANS/.test(canonical)) failures.push('subscription-management must validate plan codes and derive pricing server-side')
if (!/\['owner',\s*'admin'\]/.test(canonical)) failures.push('subscription-management plan changes must remain owner/admin-only')
if (/body\.(amount|amountKobo|amount_kobo|price|priceCents)/.test(canonical)) failures.push('subscription-management must not trust client-supplied payment amounts')
if (!/payment_transactions/.test(canonical) || !/status:\s*'pending'/.test(canonical)) failures.push('subscription-management must create a pending server-side payment ledger before provider initialization')
// The claim assertion must tolerate formatting: requiring minified spacing
// made a correctly written, prettier-formatted claim fail the gate.
const claimsPending = (text) =>
  /\.eq\(\s*['"]status['"]\s*,\s*['"]pending['"]\s*\)/.test(text) &&
  /\.select\(\s*['"]id['"]\s*\)/.test(text)
if (!claimsPending(webhook)) failures.push('paystack-webhook must atomically claim a pending ledger row before settlement side effects')
if (!claimsPending(verify)) failures.push('paystack-verify must atomically claim a pending ledger row before settlement side effects')
if (!/provider_reference/.test(webhook) || !/provider_reference/.test(verify)) failures.push('payment settlement must remain tied to the provider reference')
if (!/AbortController/.test(canonical) || !/signal:\s*controller\.signal/.test(canonical)) failures.push('subscription-management Paystack initialization must have a hard request timeout')
if (!/AbortController/.test(email) || !/signal:\s*controller\.signal/.test(email)) failures.push('email-service Resend delivery must have a hard request timeout')
if (!/enforce_subscription_checkout_rate_limit/.test(checkoutRateLimit) || !/pg_advisory_xact_lock/.test(checkoutRateLimit) || !/subscription_checkout/.test(checkoutRateLimit)) failures.push('subscription checkout ledger must have a serialized database rate-limit guard')
if (failures.length) { console.error('SECURITY: payment entrypoint audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: payment entrypoint audit passed — canonical checkout is owner/admin-only, server-priced and ledger-backed; settlement paths are replay/race guarded; checkout creation is DB-rate-limited; legacy routes are retired; provider calls are timeout-bounded.')
