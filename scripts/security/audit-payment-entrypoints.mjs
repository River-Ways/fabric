#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const legacy = readFileSync('supabase/functions/paystack-initialize/index.ts', 'utf8')
const canonical = readFileSync('supabase/functions/subscription-checkout/index.ts', 'utf8')

const failures = []
if (!/RETIRED[\s\S]*subscription-checkout/i.test(legacy) || !/status:\s*410/.test(legacy)) {
  failures.push('paystack-initialize must remain a retired 410 endpoint')
}
if (/amount_kobo\s*[,}]/.test(canonical) || /body\.amount_kobo/.test(canonical)) {
  failures.push('subscription-checkout must not trust a client-supplied subscription amount')
}
if (!/pricing_tiers/.test(canonical) || !/FALLBACK/.test(canonical)) {
  failures.push('subscription-checkout must derive pricing from the canonical server-side pricing source')
}
if (!/VAT_RATE/.test(canonical) || !/baseAmountKobo/.test(canonical)) {
  failures.push('subscription-checkout must calculate the payable amount server-side')
}

if (failures.length) {
  console.error('SECURITY: payment entrypoint audit failed:')
  for (const failure of failures) console.error(`- ${failure}`)
  process.exit(1)
}

console.log('SECURITY: payment entrypoint audit passed — canonical pricing is server-side and legacy initializer is retired.')
