#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const migration = readFileSync('supabase/migrations/20261013100000_fix_sso_provider_lookup_return.sql', 'utf8')
const test = readFileSync('tests/database/24_sso_provider_lookup_return.sql', 'utf8')
const verifier = readFileSync('scripts/verify-local-ci.sh', 'utf8')
const failures = []

if (!/RETURNS jsonb[\s\S]*?LANGUAGE plpgsql[\s\S]*?SECURITY DEFINER[\s\S]*?SET search_path = public, pg_temp/i.test(migration)) failures.push('public SSO lookup must retain its JSON contract and an explicit safe search_path')
if (!/INTO v_providers[\s\S]*?RETURN v_providers/i.test(migration)) failures.push('provider aggregation must be captured and returned rather than executing a destination-less SELECT')
if (!/WHERE sp\.business_id = v_business_id\s+AND sp\.enabled = TRUE/i.test(migration)) failures.push('public lookup must expose only enabled providers')
if (!/jsonb_build_object\([\s\S]*?'provider', sp\.provider[\s\S]*?'label', COALESCE\(NULLIF\(sp\.label, ''\), sp\.provider\)/i.test(migration)) failures.push('public lookup must expose only provider and display label')
if (!/REVOKE ALL ON FUNCTION public\.get_enabled_sso_providers\(text\) FROM PUBLIC/i.test(migration) || !/GRANT EXECUTE ON FUNCTION public\.get_enabled_sso_providers\(text\) TO anon, authenticated, service_role/i.test(migration)) failures.push('public SSO lookup grants must be explicit')
if (!/jsonb_array_length\(v_result\) <> 1/.test(test) || !/unknown business slug must return an empty array/.test(test) || !/blank business slug must return an empty array/.test(test)) failures.push('database regression must cover enabled provider, missing slug, and blank slug cases')
if (!/db:24_sso_provider_lookup_return/.test(verifier) || !/tests\/database\/24_sso_provider_lookup_return\.sql/.test(verifier)) failures.push('zero-cost local verification must execute the SSO database regression')
if (/private-client-id|disabled-client-id/.test(migration)) failures.push('test fixture secrets must not be present in the migration')

if (failures.length) {
  console.error('SECURITY: SSO provider lookup audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: SSO provider lookup audit passed — returned JSON, enabled-only metadata, explicit grants, and regression coverage.')
