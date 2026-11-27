#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const migration = readFileSync('supabase/migrations/20261119221500_harden_manual_time_entry_identity.sql', 'utf8')
const test = readFileSync('tests/database/49_manual_time_entry_identity.sql', 'utf8')
const ui = readFileSync('src/pages/TimeTracking.tsx', 'utf8')
const failures = []
if (!/auth\.uid\(\) IS NULL/.test(migration)) failures.push('manual time entry must require an authenticated caller')
if (!/FROM public\.get_current_staff\(\)/.test(migration)) failures.push('manual time entry must resolve an active membership')
if (!/JOIN public\.staff AS s ON s\.id = current_staff\.id/.test(migration)) failures.push('business and staff IDs must come from the same membership row')
if (!/s\.business_id = p_business_id/.test(migration)) failures.push('explicit RPC must verify the selected business membership')
if (!/p_business_id: staff\.business_id/.test(ui)) failures.push('time tracking UI must pass its selected business to the RPC')
if (!/selected business did not resolve/.test(test)) failures.push('database regression must cover selected-business identity binding')
if (!/ORDER BY s\.created_at ASC NULLS LAST, s\.id ASC/.test(migration)) failures.push('multi-business membership resolution must be deterministic')
if (!/p_end_time <= p_start_time/.test(migration)) failures.push('manual time entry must reject invalid time ranges')
if (!/REVOKE ALL ON FUNCTION public\.add_manual_time_entry[\s\S]*FROM PUBLIC, anon, service_role/.test(migration)) failures.push('manual time entry must not be executable by public, anon, or service_role')
if (!/GRANT EXECUTE ON FUNCTION public\.add_manual_time_entry[\s\S]*TO authenticated/.test(migration)) failures.push('authenticated execute grant must remain available')
if (!/multiple business memberships/.test(test) && !/same active membership/.test(test)) failures.push('database regression must cover multi-business identity binding')
if (!/inactive membership created a manual time entry/.test(test)) failures.push('database regression must reject inactive memberships')
if (!/invalid time interval was accepted/.test(test)) failures.push('database regression must reject invalid time ranges')

if (failures.length) {
  console.error('SECURITY: manual time entry audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: manual time entry audit passed — authenticated active membership, consistent tenant identity, and valid intervals.')
