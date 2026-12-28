#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const paystackLegacy = readFileSync('supabase/functions/paystack-initialize/index.ts', 'utf8')
const subscriptionLegacy = readFileSync('supabase/functions/subscription-checkout/index.ts', 'utf8')
const canonical = readFileSync('supabase/functions/subscription-management/index.ts', 'utf8')
const webhook = readFileSync('supabase/functions/paystack-webhook/index.ts', 'utf8')
const paddleWebhook = readFileSync('supabase/functions/paddle-webhook/index.ts', 'utf8')
const atomicSettlement = readFileSync('supabase/migrations/20261228210000_atomic_provider_payment_settlement.sql', 'utf8')
const verify = readFileSync('supabase/functions/paystack-verify/index.ts', 'utf8')
const paddleVerify = readFileSync('supabase/functions/paddle-verify/index.ts', 'utf8')
const email = readFileSync('supabase/functions/email-service/index.ts', 'utf8')
const checkoutRateLimit = readFileSync('supabase/migrations/20260914195000_harden_payment_checkout_rate_limit.sql', 'utf8')
const paddleCheckout = readFileSync('supabase/functions/paddle-checkout/index.ts', 'utf8')
const appRoot = readFileSync('src/App.tsx', 'utf8')
const subscriptionPage = readFileSync('src/pages/Subscription.tsx', 'utf8')
const cloudflareWorker = readFileSync('cloudflare/worker.ts', 'utf8')
const nativeReturn = readFileSync('src/lib/nativeCheckoutReturn.ts', 'utf8')
const paddleClient = readFileSync('src/lib/paddle.ts', 'utf8')
const paymentProof = readFileSync('scripts/payment-production-proof.mjs', 'utf8')
const failures = []
// RETIRED is asserted as a marker anywhere in the file, and the retirement is
// confirmed by the 410 status plus the successor named in the response. This
// avoids coupling the gate to a particular import order or line layout.
const retired = (text, successor) =>
  /RETIRED/.test(text) && /status:\s*410/.test(text) && text.includes(successor)
if (!retired(paystackLegacy, 'subscription-management')) failures.push('paystack-initialize must remain a retired 410 endpoint')
if (!retired(subscriptionLegacy, 'subscription-management')) failures.push('subscription-checkout must remain a retired 410 endpoint')
if (!/plan_price_cents/.test(canonical) || !/VALID_PLANS/.test(canonical)) failures.push('subscription-management must validate plan codes and derive pricing server-side')
if (!/parseStrictJsonObject\(req\)/.test(canonical)) failures.push('subscription-management must reject malformed/non-object/oversized request bodies')
if (!/parseStrictJsonObject\(req\)/.test(verify) || !/rejectUnknownFields\(body,\s*\['reference'\]\)/.test(verify)) failures.push('paystack-verify must strictly validate JSON and accept only a bounded reference field')
if (!/parseStrictJsonObject\(req\)/.test(paddleVerify) || !/rejectUnknownFields\(body,\s*\['reference'\]\)/.test(paddleVerify)) failures.push('paddle-verify must strictly validate JSON and accept only a bounded reference field')
if (/\.or\(\s*`[^`]*\$\{reference\}/s.test(paddleVerify)) failures.push('paddle-verify must not interpolate caller-controlled references into PostgREST filter expressions')
if (!/\.contains\(\s*['"]metadata['"]\s*,\s*\{\s*internal_reference:\s*reference\s*\}\s*\)/.test(paddleVerify)) failures.push('paddle-verify must query internal references with structured JSON containment rather than filter-string interpolation')
if (!/parseStrictJsonObject\(req\)/.test(paddleCheckout) || !/rejectUnknownFields\(body,\s*\['nativeApp',\s*'planCode',\s*'billingCycle',\s*'attribution'\]\)/.test(paddleCheckout)) failures.push('paddle-checkout must strictly validate JSON and reject unknown top-level fields')
if (!/Invalid billing cycle/.test(paddleCheckout) || !/allowedAttributionKeys/.test(paddleCheckout)) failures.push('paddle-checkout must reject invalid billing cycles and unknown attribution fields')
if (!/rejectUnknownFields\(body,\s*allowedFields\[action\]\)/.test(canonical)) failures.push('subscription-management must reject unknown top-level fields per action')
if (!/Invalid billing cycle/.test(canonical) || !/Invalid currency/.test(canonical)) failures.push('subscription-management must reject invalid billing-cycle and currency values')
if (!/attributionKeys/.test(canonical) || !/Object\.keys\(attribution\)\.some/.test(canonical)) failures.push('subscription-management must reject unknown attribution fields')
if (!/\['owner',\s*'admin'\]/.test(canonical)) failures.push('subscription-management plan changes must remain owner/admin-only')
const billingRoleGuardIndex = canonical.indexOf("if(!['owner','admin'].includes(staff.role))")
const billingStatusIndex = canonical.indexOf("if(action==='status')")
if (billingRoleGuardIndex < 0 || billingStatusIndex < 0 || billingRoleGuardIndex > billingStatusIndex) failures.push('subscription-management billing status must be authorized before returning subscription and payment ledger data')
if (/body\.(amount|amountKobo|amount_kobo|price|priceCents)/.test(canonical)) failures.push('subscription-management must not trust client-supplied payment amounts')
if (!/payment_transactions/.test(canonical) || !/status:\s*'pending'/.test(canonical)) failures.push('subscription-management must create a pending server-side payment ledger before provider initialization')
// The claim assertion must tolerate formatting: requiring minified spacing
// made a correctly written, prettier-formatted claim fail the gate.
const claimsPending = (text) =>
  /\.eq\(\s*['"]status['"]\s*,\s*['"]pending['"]\s*\)/.test(text) &&
  /\.select\(\s*['"]id['"]\s*\)/.test(text)
if (!/admin\.rpc\(\s*['\"]settle_provider_payment['\"]/.test(webhook)) failures.push('paystack-webhook success must use the atomic database settlement RPC')
if (!/admin\.rpc\(\s*['\"]settle_provider_payment['\"]/.test(paddleWebhook)) failures.push('paddle-webhook success must use the atomic database settlement RPC')
if (!/amount_cents:\s*catalogCents/.test(paddleCheckout)) failures.push('paddle-checkout must persist the verified catalogue amount before creating the provider transaction')
if (!/persistError \|\| !persistedLedger/.test(paddleCheckout)) failures.push('paddle-checkout must fail closed unless the provider transaction reference is persisted to the canonical ledger')
if (!/p_expected_amount_cents/.test(paddleWebhook + webhook)) failures.push('provider webhooks must pass the expected amount separately from the settled total')
if (!/FOR UPDATE/.test(atomicSettlement) || !/payment_webhook_events/.test(atomicSettlement) || !/subscription_payments/.test(atomicSettlement) || !/business_subscriptions/.test(atomicSettlement) || !/public\.payments/.test(atomicSettlement) || !/public\.invoices/.test(atomicSettlement)) failures.push('atomic provider settlement must lock the canonical ledger and commit all dependent money/subscription/event records in one transaction')
if (/from\(['\"]business_subscriptions['\"]\)\.upsert/.test(webhook + paddleWebhook)) failures.push('provider webhooks must not write subscriptions outside the atomic settlement RPC')
if (!claimsPending(verify)) failures.push('paystack-verify must atomically claim a pending ledger row before settlement side effects')
if (!/provider_reference/.test(webhook) || !/provider_reference/.test(verify)) failures.push('payment settlement must remain tied to the provider reference')
if (!/AbortController/.test(canonical) || !/signal:\s*controller\.signal/.test(canonical)) failures.push('subscription-management Paystack initialization must have a hard request timeout')
// Payment-return contract: every hosted checkout must land on the same authenticated Avenize subscription surface.
// Provider success never grants access by redirect alone; the page extracts the reference and verifies it server-side.
if (!/callback_url:\s*`\$\{appUrl\}\/app\/subscription\?reference=\$\{reference\}/.test(canonical)) failures.push('Paystack checkout must use the canonical /app/subscription?reference= return destination')
if (!/checkout:\s*\{\s*url:\s*`\$\{appUrl\}\/app\/subscription\?provider=paddle&reference=/.test(paddleCheckout)) failures.push('Paddle server checkout must use the canonical /app/subscription?provider=paddle&reference= return destination')
if (!/successUrl:\s*`\$\{window\.location\.origin\}\/app\/subscription\?provider=paddle&reference=\$\{encodeURIComponent\(transactionId\)\}/.test(paddleClient)) failures.push('Paddle.js checkout must preserve the Paddle transaction reference on return')
if (!/tx\.metadata\?\.attribution/.test(paymentProof) || !/attribution\.source !== 'production-proof'/.test(paymentProof) || !/attribution\.medium !== 'e2e'/.test(paymentProof)) failures.push('production payment proof must fail unless E2E attribution is persisted in the settled ledger row')
if (!/PaymentReturnLanding/.test(appRoot) || !/params\.get\('reference'\) \|\| params\.get\('trxref'\)/.test(appRoot)) failures.push('App root must deterministically forward provider references to Subscription & Billing')
if (!/verifyPaymentReturn\(reference, provider\)/.test(subscriptionPage)) failures.push('Subscription & Billing must verify returned payment references server-side')
if (!/url\.pathname === '\/'/.test(cloudflareWorker) || !/url\.searchParams\.get\('reference'\) \|\| url\.searchParams\.get\('trxref'\)/.test(cloudflareWorker)) failures.push('Cloudflare marketing root must bridge provider returns instead of stranding customers on homepage')
if (!/nativeCheckoutReturnUrl/.test(nativeReturn) || !/NATIVE_RETURN_FLAG/.test(nativeReturn)) failures.push('Native checkout must preserve the canonical provider-return handoff contract')
if (!/AbortController/.test(email) || !/signal:\s*controller\.signal/.test(email)) failures.push('email-service Resend delivery must have a hard request timeout')
if (!/enforce_subscription_checkout_rate_limit/.test(checkoutRateLimit) || !/pg_advisory_xact_lock/.test(checkoutRateLimit) || !/subscription_checkout/.test(checkoutRateLimit)) failures.push('subscription checkout ledger must have a serialized database rate-limit guard')
if (failures.length) { console.error('SECURITY: payment entrypoint audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: payment entrypoint audit passed — canonical checkout is owner/admin-only, server-priced and ledger-backed; settlement paths are replay/race guarded; checkout creation is DB-rate-limited; legacy routes are retired; provider calls are timeout-bounded.')
