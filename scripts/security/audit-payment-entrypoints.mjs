#!/usr/bin/env node
import { readFileSync } from 'node:fs'
const paystackLegacy = readFileSync('supabase/functions/paystack-initialize/index.ts', 'utf8')
const subscriptionLegacy = readFileSync('supabase/functions/subscription-checkout/index.ts', 'utf8')
const canonical = readFileSync('supabase/functions/subscription-management/index.ts', 'utf8')
const webhook = readFileSync('supabase/functions/paystack-webhook/index.ts', 'utf8')
const verify = readFileSync('supabase/functions/paystack-verify/index.ts', 'utf8')
const reconcile = readFileSync('supabase/functions/paystack-reconcile/index.ts', 'utf8')
const atomicSettlement = readFileSync('supabase/migrations/20261021001500_paystack_atomic_settlement.sql', 'utf8')
const settlementUniqueness = readFileSync('supabase/migrations/20261021000500_paystack_settlement_reference_uniqueness.sql', 'utf8')
const paddleVerify = readFileSync('supabase/functions/paddle-verify/index.ts', 'utf8')
const paddleWebhook = readFileSync('supabase/functions/paddle-webhook/index.ts', 'utf8')
const paddleAtomic = readFileSync('supabase/migrations/20261021003500_paddle_atomic_settlement.sql', 'utf8')
const paddleValidation = readFileSync('supabase/functions/_shared/paddleSettlement.ts', 'utf8')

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
if (!/parseStrictJsonObject\(req\)/.test(verify) || !/rejectUnknownFields\(\s*(?:body|requestBody),\s*\['reference'\]\)/.test(verify)) failures.push('paystack-verify must strictly validate JSON and accept only a bounded reference field')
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
// A compare-and-swap ledger status change is NOT atomic settlement: the
// accounting/entitlement/invoice side effects must share a DB transaction.
const usesAtomicRpc = text => /\.rpc\(\s*['"]settle_verified_paystack_payment['"]/.test(text)
if (![webhook, verify, reconcile].every(usesAtomicRpc)) failures.push('every Paystack success path must call the shared atomic settlement RPC')
if (!/for update/i.test(atomicSettlement) || !/security definer/i.test(atomicSettlement) ||
    !/revoke all on function public\.settle_verified_paystack_payment/i.test(atomicSettlement) ||
    !/to service_role/i.test(atomicSettlement)) failures.push('atomic settlement must lock the ledger row and restrict execution to service_role')
for (const name of ['payment_transactions', 'business_subscriptions', 'subscription_payments', 'invoices', 'payments']) {
  if (!atomicSettlement.includes('public.' + name)) failures.push('atomic settlement must include ' + name)
}
if (!/subscription_payments_paystack_reference_unique/.test(settlementUniqueness) ||
    !/payments_paystack_reference_unique/.test(settlementUniqueness)) failures.push('Paystack settlement reference uniqueness migrations')
if ([webhook, verify, reconcile].some(text => /\.update\(\{\s*status:\s*['"]success['"]/.test(text))) {
  failures.push('Edge functions must never set ledger success before atomic accounting settles')
}
if (!/provider_reference/.test(webhook) || !/provider_reference/.test(verify)) failures.push('payment settlement must remain tied to the provider reference')
if (!webhook.includes('providerData.reference !== reference') ||
    !verify.includes('providerData.reference !== reference') ||
    !reconcile.includes('p.reference !== tx.provider_reference') ||
    !reconcile.includes('p.reference !== testReference')) {
  failures.push('Paystack verification must bind both terminal success and failure to the exact provider reference')
}
if (!verify.includes(".eq('is_active', true)") ||
    !reconcile.includes(".eq('is_active', true)")) {
  failures.push('Suspended business staff must not verify or reconcile Paystack transactions')
}
if (!/\.in\(\s*['"]role['"]\s*,\s*\['owner',\s*'admin'\]\)/.test(reconcile)) {
  failures.push('Paystack external reconciliation must require active business owner/admin')
}
if (!atomicSettlement.includes('Successful ledger has no matching accounting settlement') ||
    !atomicSettlement.includes('Verified payment exceeds invoice remaining balance') ||
    !atomicSettlement.includes('start_date <= excluded.start_date')) {
  failures.push('Atomic Paystack settlement must prevent false replay success, over-credit and stale plan overwrite')
}

// Paddle USD must observe the same ledger -> receipts -> accounting atomicity
// guarantees as Paystack NGN, with a server-owned price and exact reference.
if (!/\.rpc\(\s*['"]settle_verified_paddle_subscription['"]/.test(paddleWebhook))
  failures.push('Paddle transaction.completed must call the atomic settlement RPC')
if (!/security definer/i.test(paddleAtomic) || !/for update/i.test(paddleAtomic) ||
    !/revoke all on function public\.settle_verified_paddle_subscription/i.test(paddleAtomic) ||
    !/to service_role/i.test(paddleAtomic))
  failures.push('Paddle database settlement must be row-locked and service-role-only')
for (const table of ['payment_transactions', 'business_subscriptions', 'subscription_payments', 'payments']) {
  if (!paddleAtomic.includes('public.' + table))
    failures.push('Paddle settlement must atomically include ' + table)
}
if (!paddleAtomic.includes('business_subscriptions_provider_check') ||
    !paddleAtomic.includes("'paddle'") ||
    !paddleAtomic.includes('subscription_payments_paddle_reference_unique') ||
    !paddleAtomic.includes('payments_paddle_reference_unique'))
  failures.push('Paddle provider schema and unique reference indexes must be defined')
if (!paddleWebhook.includes('buildPaddleSettlementArgs') ||
    !paddleValidation.includes('custom.business_id !== ledger.business_id') ||
    !paddleValidation.includes('subtotal !== checkoutExpected') ||
    !paddleValidation.includes('grandTotal !== total') ||
    !paddleValidation.includes('credit !== 0'))
  failures.push('Paddle webhook must enforce signed transaction business, price and credit evidence')
if (!paddleCheckout.includes('expected_price_cents: catalogCents') ||
    !paddleCheckout.includes('if (linkError || !linked?.length)'))
  failures.push('Paddle checkout must commit the server price and provider transaction reference')
if (!paddleVerify.includes(".eq('is_active', true)") || !paddleCheckout.includes(".eq('is_active', true)"))
  failures.push('Paddle checkout and browser verification must reject suspended staff')
if (paddleWebhook.includes(".update({\n      status: 'success'") ||
    /\.from\(['"]payment_transactions['"]\)\.update\(\{\s*status:\s*['"]success['"]/.test(paddleWebhook))
  failures.push('Paddle webhook must not mark success ahead of atomic accounting')
if (!paddleWebhook.includes("'apply_verified_paddle_lifecycle'") ||
    !paddleAtomic.includes("bs.provider_subscription_code = p_subscription_id") ||
    !paddleAtomic.includes("bs.paddle_last_event_at < p_occurred_at") ||
    !paddleAtomic.includes("p_occurred_at >= bs.start_date") &&
    !paddleAtomic.includes("bs.start_date <= p_occurred_at")) {
  failures.push('Paddle lifecycle changes must be provider-bound, role-restricted and monotonic')
}

if (!/AbortController/.test(canonical) || !/signal:\s*controller\.signal/.test(canonical)) failures.push('subscription-management Paystack initialization must have a hard request timeout')
// Payment-return contract: every hosted checkout must land on the same authenticated Avenize subscription surface.
// Provider success never grants access by redirect alone; the page extracts the reference and verifies it server-side.
if (!/callback_url:\s*`\$\{appUrl\}\/app\/subscription\?reference=\$\{reference\}/.test(canonical)) failures.push('Paystack checkout must use the canonical /app/subscription?reference= return destination')
if (!/checkout:\s*\{\s*url:\s*`\$\{appUrl\}\/app\/subscription\?provider=paddle&reference=/.test(paddleCheckout)) failures.push('Paddle server checkout must use the canonical /app/subscription?provider=paddle&reference= return destination')
if (!/successUrl:\s*`\$\{window\.location\.origin\}\/app\/subscription\?provider=paddle&reference=\$\{encodeURIComponent\(transactionId\)\}/.test(paddleClient)) failures.push('Paddle.js checkout must preserve the Paddle transaction reference on return')
if (!paymentProof.includes('await verifyAccountingProof(ref)') ||
    !paymentProof.includes('tests/database/44_ads_payment_reference_proof.sql') ||
    !paymentProof.includes('ADS_PRODUCTION_PGHOST') ||
    paymentProof.includes('/auth/v1/admin/users')) {
  failures.push('Production payment proof must verify one real accounting/receipt entry without provisioning or deleting production users')
}
if (!/tx\.metadata\?\.attribution/.test(paymentProof) || !/attribution\.source !== 'production-proof'/.test(paymentProof) || !/attribution\.medium !== 'e2e'/.test(paymentProof)) failures.push('production payment proof must fail unless E2E attribution is persisted in the settled ledger row')
if (!/PaymentReturnLanding/.test(appRoot) || !/params\.get\('reference'\) \|\| params\.get\('trxref'\)/.test(appRoot)) failures.push('App root must deterministically forward provider references to Subscription & Billing')
if (!/verifyPaymentReturn\(reference, provider\)/.test(subscriptionPage)) failures.push('Subscription & Billing must verify returned payment references server-side')
if (!/url\.pathname === '\/'/.test(cloudflareWorker) || !/url\.searchParams\.get\('reference'\) \|\| url\.searchParams\.get\('trxref'\)/.test(cloudflareWorker)) failures.push('Cloudflare marketing root must bridge provider returns instead of stranding customers on homepage')
if (!/nativeCheckoutReturnUrl/.test(nativeReturn) || !/NATIVE_RETURN_FLAG/.test(nativeReturn)) failures.push('Native checkout must preserve the canonical provider-return handoff contract')
if (!/AbortController/.test(email) || !/signal:\s*controller\.signal/.test(email)) failures.push('email-service Resend delivery must have a hard request timeout')
if (!/enforce_subscription_checkout_rate_limit/.test(checkoutRateLimit) || !/pg_advisory_xact_lock/.test(checkoutRateLimit) || !/subscription_checkout/.test(checkoutRateLimit)) failures.push('subscription checkout ledger must have a serialized database rate-limit guard')
if (failures.length) { console.error('SECURITY: payment entrypoint audit failed:'); failures.forEach(f => console.error(`- ${f}`)); process.exit(1) }
console.log('SECURITY: payment entrypoint audit passed — canonical checkout is owner/admin-only, server-priced and ledger-backed; settlement paths are replay/race guarded; checkout creation is DB-rate-limited; legacy routes are retired; provider calls are timeout-bounded.')
