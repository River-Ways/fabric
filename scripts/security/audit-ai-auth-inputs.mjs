#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const read = (path) => readFileSync(path, 'utf8')
const ask = read('supabase/functions/ask-avenize/index.ts')
const plan = read('supabase/functions/sarah-plan/index.ts')
const webauthn = read('supabase/functions/webauthn/index.ts')
const reconcile = read('supabase/functions/paystack-reconcile/index.ts')
const capture = read('supabase/functions/capture-process/index.ts')
const automation = read('supabase/functions/execute-automation/index.ts')
const exportData = read('supabase/functions/export-business-data/index.ts')
const intent = read('supabase/functions/parse-intent/index.ts')
const exportUi = read('src/pages/DataExport.tsx')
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

requirePattern(capture, /parseStrictJsonObject\(req\)/, 'Meeting capture processing must enforce bounded strict JSON parsing')
requirePattern(capture, /rejectUnknownFields\(body,\s*\[["']capture_id["']\]\)/, 'Meeting capture processing must accept only capture_id')
requirePattern(capture, /valid capture_id is required/, 'Meeting capture processing must validate the capture UUID')

requirePattern(automation, /parseStrictJsonObject\(req\)/, 'Automation execution must enforce bounded strict JSON parsing')
requirePattern(automation, /rejectUnknownFields\(body,\s*\[['"]trigger['"],\s*['"]payload['"],\s*['"]automation_id['"]\]\)/, 'Automation execution must reject unknown fields')
requirePattern(automation, /payload must be a JSON object/, 'Automation execution must reject non-object payloads')
requirePattern(automation, /Invalid automation_id/, 'Automation execution must validate the optional automation UUID')

requirePattern(exportData, /parseStrictJsonObject\(req\)/, 'Business data export must enforce bounded strict JSON parsing')
requirePattern(exportData, /rejectUnknownFields\(body,\s*\[["']businessId["']\]\)/, 'Business data export must accept only businessId')
requirePattern(exportData, /invalid_business_id/, 'Business data export must validate the requested business UUID')

requirePattern(intent, /parseStrictJsonObject\(req\)/, 'Intent parsing must enforce bounded strict JSON parsing')
requirePattern(intent, /rejectUnknownFields\(body,\s*\[['"]text['"],\s*['"]agent_id['"]\]\)/, 'Intent parsing must reject unknown fields')
requirePattern(intent, /text\.length > 2000/, 'Intent parsing must bound caller-supplied text')
requirePattern(exportUi, /body:\s*\{\s*businessId:\s*staff\.business_id\s*\}/, 'Data export UI must send only the selected business scope')

if (failures.length) {
  console.error('SECURITY: AI/auth request validation audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: AI/auth request validation audit passed — bounded JSON, strict fields, typed values, action-specific WebAuthn schemas, export scope, and automation payload contracts.')
