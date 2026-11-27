#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/ask-avenize/index.ts', 'utf8')
const failures = []

if (!/userClient\.auth\.getUser\(\)/.test(source)) failures.push('Sarah must verify the caller with the Supabase Auth service')
if (!/from\(['"]staff['"]\)[\s\S]*?\.eq\(['"]user_id['"],\s*user\.id\)[\s\S]*?\.eq\(['"]active['"],\s*true\)[\s\S]*?\.eq\(['"]is_active['"],\s*true\)/.test(source)) failures.push('Sarah must require both synchronized active membership flags')
if (!/if\(!staff\?\.business_id\)/.test(source)) failures.push('Sarah must fail closed when no active business membership exists')
if (!/service\.from\(['"]copilot_messages['"]\)[\s\S]*?\.eq\(['"]business_id['"],\s*staff\.business_id\)/.test(source)) failures.push('privileged conversation writes must use the server-resolved business id')

if (failures.length) {
  console.error('SECURITY: Sarah authorization audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: Sarah authorization audit passed — verified user, active membership, and server-derived tenant scope.')
