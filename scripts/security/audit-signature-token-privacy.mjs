#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const migration = readFileSync('supabase/migrations/20261119221600_minimize_public_signer_contact_data.sql', 'utf8')
const test = readFileSync('tests/database/50_signature_signer_privacy.sql', 'utf8')
const failures = []
if (!/jsonb_build_object\([\s\S]*?'email', v_signer\.email/.test(migration)) failures.push('current signer must retain their own email')
if (/jsonb_build_object\([\s\S]*?'email', s\.email/.test(migration)) failures.push('peer signer email must not be included in all_signers')
if (!/GRANT EXECUTE ON FUNCTION public\.get_signature_request_by_token\(text\)[\s\S]*TO anon, authenticated, service_role/.test(migration)) failures.push('public signing link flow must remain available to anon')
if (!/REVOKE ALL ON FUNCTION public\.get_signature_request_by_token\(text\) FROM PUBLIC/.test(migration)) failures.push('PUBLIC must not inherit signing RPC access')
if (!/other\.signer@private\.test/.test(test) || !/all_signers contains an email field/.test(test)) failures.push('database regression must prove peer email is not returned')

if (failures.length) {
  console.error('SECURITY: signature token privacy audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: signature token privacy audit passed — current signer contact retained; peer emails excluded.')
