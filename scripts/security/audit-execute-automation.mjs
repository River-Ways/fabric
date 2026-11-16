#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/execute-automation/index.ts', 'utf8')
const failures = []

if (!/source_automation_id:\s*automation\.id/.test(source)) failures.push('cashflow entries must retain their source automation identity')
if (!/source_event_key:\s*eventKey/.test(source)) failures.push('cashflow entries must persist the stable source event key')
if (!/onConflict:\s*['"]source_automation_id,source_event_key['"]/.test(source)) failures.push('cashflow posting must ignore duplicate automation event deliveries')
if (!/Cashflow automation requires a stable event key/.test(source)) failures.push('cashflow posting must fail closed without an idempotency key')
if (!/idempotency_key/.test(source) || !/event_key/.test(source)) failures.push('manual and scheduled runs must propagate a stable idempotency key')
if (!/from\(['"]automation_runs['"]\)[\s\S]*?idempotency_key:\s*eventKey/.test(source)) failures.push('automation execution must claim the shared event ledger before actions')
if (!/status:\s*['"]running['"]/.test(source) || !/Duplicate event already claimed/.test(source)) failures.push('automation event claims must prevent concurrent/replayed side effects')
if (!/rpc\(['"]apply_automation_deal_update['"]/.test(source)) failures.push('deal update actions must use the transactional effect-idempotency RPC')
if (!/from\(['"]merit_entries['"]\)/.test(source)) failures.push('merit awards must write to the canonical staff-linked merit ledger')

if (!/parseStrictJsonObject\(req\)/.test(source)) failures.push('automation requests must be bounded strict JSON objects')
if (!/const scheduledBackendRun = trustedBackendCaller && !trigger/.test(source)) failures.push('the trusted database scheduler contract must support automation_id/business_id without a trigger field')
if (!/query = query\.eq\(['"]business_id['"],\s*body\.business_id\)\.eq\(['"]trigger_type['"],\s*['"]schedule['"]\)/.test(source)) failures.push('scheduled backend runs must be restricted to the requested business and schedule automations')
if (!/Authenticated manual runs require a valid automation_id/.test(source)) {
  failures.push('authenticated manual runs must select exactly one automation')
}
if (!/executionPayload\s*=\s*\{\s*user_id:\s*user\.id,\s*\.\.\.\(idempotencyKey\s*\?\s*\{\s*event_key:\s*idempotencyKey\s*\}\s*:\s*\{\}\)\s*\}/.test(source)) {
  failures.push('authenticated manual runs must derive actor payload from the verified JWT')
}
if (!/query\s*=\s*query\.eq\('id',\s*automation_id\)/.test(source)
  || !/query\s*=\s*query\.eq\('business_id',\s*callerBusinessId\)/.test(source)) {
  failures.push('authenticated manual runs must bind the automation id to the resolved business')
}
if (/execute(?:SendNotification|CreateTask|PostToChat|AwardMerit|AddToCashflow|UpdateDeal)\(supabase,\s*automation,\s*payload\)/.test(source)) {
  failures.push('untrusted request payload must not reach privileged automation action handlers')
}
if ((source.match(/trigger_event:\s*\{\s*trigger,\s*payload:\s*executionPayload\s*\}/g) || []).length < 2) {
  failures.push('automation run logs must record the same sanitized payload used for execution')
}

if (!/if\s*\(!resolution\.membership\.id\)/.test(source)) failures.push('manual runs must require a direct staff identity, not organization-only access')
if (!/resolveActiveAutomationRecipient/.test(source)) failures.push('automation recipients must resolve canonical tenant-scoped staff and user identities')
if (!/assigneeId\s*=\s*assignee\.id/.test(source) || !/assignee_id:\s*assigneeId/.test(source)) failures.push('task assignments must persist the resolved tenant-scoped staff id')
if (!/from\(['"]channel_members['"]\)[\s\S]*?eq\(['"]staff_id['"],\s*creatorId\)/.test(source)) failures.push('chat posting must prove the verified automation creator belongs to the selected channel')
if (!/async function resolveAutomationCreator[\s\S]*?eq\(['"]id['"],\s*automation\.created_by\)[\s\S]*?eq\(['"]business_id['"],\s*automation\.business_id\)[\s\S]*?not\(['"]active['"],\s*['"]is['"],\s*false\)[\s\S]*?not\(['"]is_active['"],\s*['"]is['"],\s*false\)/.test(source)) failures.push('automation creator attribution must resolve an active staff identity inside the automation business')
if (!/\.not\(['"]active['"],\s*['"]is['"],\s*false\)[\s\S]*?\.not\(['"]is_active['"],\s*['"]is['"],\s*false\)/.test(source)) failures.push('recipient checks must preserve NULL legacy flags and exclude explicit inactive memberships')
if (!/notifications['"]\)\.insert\(\{\s*user_id:\s*recipient\.user_id/s.test(source)) failures.push('notifications must use canonical recipient auth user id')
if (!/from\(['"]merit_entries['"]\)\.insert\(\{[\s\S]*?staff_id:\s*recipient\.id[\s\S]*?business_id:\s*automation\.business_id/.test(source)) failures.push('merit awards must use the canonical staff identity and automation business')
if (!/from\(['"]channels['"]\).*?eq\(['"]business_id['"],\s*automation\.business_id\)/s.test(source)) failures.push('chat channels must be tenant-bound')
if (!/rpc\(['"]apply_automation_deal_update['"],\s*\{[\s\S]*?p_business_id:\s*automation\.business_id/.test(source)) failures.push('deal updates must use the transactional RPC bound to the automation business')

if (failures.length) {
  console.error('SECURITY: automation execution audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: automation execution audit passed — tenant-bound automation actions, canonical recipient identities, and verified actor payload.')
