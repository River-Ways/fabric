#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/execute-automation/index.ts', 'utf8')
const failures = []

if (!/hasDirectStaffIdentity\(resolution\.membership\)/.test(source)) {\n  failures.push('authenticated manual runs must require a direct active staff identity, not organization-only scope')\n}\nif (!/Authenticated manual runs require a valid automation_id/.test(source)) {
  failures.push('authenticated manual runs must select exactly one automation')
}
if (!/executionPayload\s*=\s*\{\s*user_id:\s*user\.id\s*\}/.test(source)) {
  failures.push('authenticated manual runs must derive actor payload from the verified JWT')
}
if (!/query\s*=\s*query\.eq\('id',\s*automation_id\)/.test(source)
  || !/query\s*=\s*query\.eq\('business_id',\s*callerBusinessId\)/.test(source)) {
  failures.push('authenticated manual runs must bind the automation id to the resolved business')
}
if (/execute(?:SendNotification|CreateTask|PostToChat|AwardMerit|AddToCashflow|UpdateDeal)\(supabase,\s*automation,\s*payload\)/.test(source)) {
  failures.push('untrusted request payload must not reach privileged automation action handlers')
}
if (!/\.eq\('business_id',\s*automation\.business_id\)[\s\S]*?\.single\(\)/.test(source)) {\n  failures.push('preliminary deal-value reads must be tenant-scoped')\n}\nif ((source.match(/trigger_event:\s*\{\s*trigger,\s*payload:\s*executionPayload\s*\}/g) || []).length < 2) {
  failures.push('automation run logs must record the same sanitized payload used for execution')
}

if (failures.length) {
  console.error('SECURITY: automation execution audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: automation execution audit passed — one tenant-bound manual automation and verified actor payload.')
