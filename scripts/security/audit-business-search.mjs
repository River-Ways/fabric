#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const migration = readFileSync('supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_business_search_explicit_scope.sql', 'utf8')
const membershipResolver = readFileSync('supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_accessible_businesses_active_flags.sql', 'utf8')
const palette = readFileSync('src/components/CommandPalette.tsx', 'utf8')
const wrapper = readFileSync('src/lib/businessOS.ts', 'utf8')
const ask = readFileSync('supabase/functions/ask-avenize/index.ts', 'utf8')
const workflow = readFileSync('.github/workflows/ci.yml', 'utf8')
const securityWorkflow = readFileSync('.github/workflows/asal5-security.yml', 'utf8')
const failures = []

if (!/DROP FUNCTION IF EXISTS public\.business_search\(text,text\[\],integer\)/i.test(migration)) {
  failures.push('legacy implicit-tenant search signature must be removed')
}
if (!/p_business_id\s+UUID\s+DEFAULT\s+NULL/i.test(migration)
  || !/get_current_accessible_businesses\(\)/i.test(migration)
  || /get_current_staff\(\)/i.test(migration)) {
  failures.push('search must validate an explicit business against the accessible-business resolver')
}
if (!/REVOKE ALL ON FUNCTION public\.business_search\(text,text\[\],integer,uuid\) FROM PUBLIC, anon/i.test(migration)
  || !/GRANT EXECUTE ON FUNCTION public\.business_search\(text,text\[\],integer,uuid\) TO authenticated/i.test(migration)) {
  failures.push('search RPC must be authenticated-only')
}
if (!/COALESCE\(s\.active, true\)/i.test(membershipResolver)
  || !/COALESCE\(s\.is_active, true\)/i.test(membershipResolver)) {
  failures.push('accessible-business resolver must match nullable active-flag semantics')
}
if (!/p_business_id:\s*businessId\s*\?\?\s*null/.test(wrapper)
  || !/businessSearch\(q,\s*undefined,\s*20,\s*activeBusinessId\)/.test(palette)) {
  failures.push('Command Palette must send the selected business to the search RPC')
}
if (!/filtered_hits AS \(SELECT \* FROM hits WHERE p_types IS NULL OR type = ANY\(p_types\)\)/i.test(migration)) {
  failures.push('business_search must honor the requested entity-type allowlist')
}
if (!/p_business_id:\s*staff\.business_id/.test(ask)) {
  failures.push('Ask Avenize entity search must send the selected business')
}
if (!workflow.includes('tests/database/52_business_search_explicit_business_scope.sql')) {
  failures.push('explicit business search database regression must run in CI')
}
if (!securityWorkflow.includes('scripts/security/audit-business-search.mjs')) {
  failures.push('business search tenant-boundary audit must run in the ASAL-5 workflow')
}

if (failures.length) {
  console.error('SECURITY: business search scope audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: business search scope audit passed — selected tenant is server-validated and used by both clients.')
