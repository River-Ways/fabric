#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const read = (path) => readFileSync(path, 'utf8')
const ask = read('supabase/functions/ask-avenize/index.ts')
const plan = read('supabase/functions/sarah-plan/index.ts')
const webauthn = read('supabase/functions/webauthn/index.ts')
const reconcile = read('supabase/functions/paystack-reconcile/index.ts')
const failures = []

function requirePattern(source, pattern, message) {
  if (!pattern.test(source)) failures.push(message)
}

for (const [name, source] of [['ask-avenize', ask], ['sarah-plan', plan]]) {
  requirePattern(source, /parseStrictJsonObject\(req\)/, name + ' must enforce bounded strict JSON parsing')
  requirePattern(source, /rejectUnknownFields\(body,\s*\['question'\]\)/, name + ' must reject every field except question')
  requirePattern(source, /typeof body\.question !== 'string'/, name + ' must reject non-string questions')
  requirePattern(source, /question\.length > 2000|q\.length > 2000/, name + ' must cap question length')
}

requirePattern(webauthn, /parseStrictJsonObject\(req\)/, 'WebAuthn must enforce bounded strict JSON parsing')
requirePattern(webauthn, /allowedFieldsByAction/, 'WebAuthn must define an action-specific field allowlist')
requirePattern(webauthn, /rejectUnknownFields\(body,\s*allowedFields\)/, 'WebAuthn must reject unknown fields for each action')
requirePattern(webauthn, /Array\.isArray\(body\.response\)/, 'WebAuthn must reject array/scalar credential responses')
requirePattern(webauthn, /body\.deviceName\.length > 80/, 'WebAuthn device names must be bounded')
requirePattern(webauthn, /body\.email\.length > 320/, 'WebAuthn email identifiers must be bounded')

requirePattern(reconcile, /parseStrictJsonObject\(req\)/, 'Paystack reconciliation must enforce bounded strict JSON parsing')
requirePattern(reconcile, /rejectUnknownFields\(body,\s*\['reference',\s*'planCode',\s*'billingCycle',\s*'currency',\s*'testReference'\]\)/, 'Paystack reconciliation must reject unknown fields')
requirePattern(reconcile, /Invalid plan code/, 'Paystack reconciliation must reject unknown plan codes')
requirePattern(reconcile, /Invalid billing cycle/, 'Paystack reconciliation must reject unknown billing cycles')
requirePattern(reconcile, /Invalid currency/, 'Paystack reconciliation must reject unknown currencies')
requirePattern(reconcile, /Use either reference or testReference, not both/, 'Paystack reconciliation must reject ambiguous reference inputs')

if (failures.length) {
  console.error('SECURITY: AI/auth request validation audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: AI/auth request validation audit passed — bounded JSON, strict fields, typed values, and action-specific WebAuthn schemas.')
