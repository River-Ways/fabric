#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/execute-automation/index.ts', 'utf8')
const failures = []

if (!/Deno\.env\.get\(['"]AUTOMATION_SECRET['"]\)/.test(source)) failures.push('automation must load its backend secret')
if (!/req\.headers\.get\(['"]X-Automation-Secret['"]\)/.test(source)) failures.push('automation must read the backend secret from a header')
if (!/providedSecret\s*!==\s*automationSecret/.test(source)) failures.push('automation must reject an invalid backend secret')
if (!/\.auth\.getUser\(\)/.test(source)) failures.push('manual execution must verify the caller JWT')
if (!/from\(['"]staff['"]\)[\s\S]*?\.eq\(['"]user_id['"],\s*user\.id\)[\s\S]*?\.eq\(['"]is_active['"],\s*true\)[\s\S]*?\.eq\(['"]active['"],\s*true\)/.test(source)) failures.push('manual execution must require both active membership flags')
if (!/query\s*=\s*query\.eq\(['"]business_id['"],\s*callerBusinessId\)/.test(source)) failures.push('manual execution must limit automation lookup to the caller business')

if (failures.length) {
  console.error('SECURITY: automation authorization audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: automation authorization audit passed — trusted secret or verified active tenant member is required.')
