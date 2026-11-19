#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/export-business-data/index.ts', 'utf8')
const failures = []
if (!/admin\.auth\.getUser\(token\)/.test(source)) failures.push('export caller identity must be verified from the bearer token')
if (!/createClient\(url, anonKey,\s*\{[\s\S]*Authorization: `Bearer \$\{token\}`/.test(source)) failures.push('caller-scoped checks must use a client carrying the caller JWT')
if (!/rpc\("can_export_business_data",\s*\{\s*p_business_id: businessId\s*\}\)/.test(source)) failures.push('business export must pass the explicit tenant to the database authorization check')
if (!/mayExport !== true/.test(source)) failures.push('business export must fail closed when authorization is not true')
if (!/memberBusinessIds\.includes\(businessId\)/.test(source)) failures.push('requested export tenant must match the caller membership')
if (!/if \(origin && !ALLOWED_ORIGINS\.has\(origin\)\)/.test(source)) failures.push('export endpoint must reject unapproved browser origins')
if (!/if \(!origin \|\| !ALLOWED_ORIGINS\.has\(origin\)\)/.test(source)) failures.push('export preflight must require an approved origin')
if (!/createSignedUrl\(storagePath, 3600/.test(source)) failures.push('export download links must have a bounded one-hour lifetime')
if (!/const storagePath = `\$\{userId\}\/\$\{businessId\}\/\$\{exportId\}\//.test(source)) failures.push('export storage path must bind user, business, and export identifiers')

if (failures.length) {
  console.error('SECURITY: business export audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: business export audit passed — verified identity, tenant authorization, exact origins, and bounded owner-scoped download.')
