#!/usr/bin/env node
/**
 * Keep untrusted pull_request validation separate from Cloudflare credentials.
 * Preview deploys may only execute from trusted main after manual confirmation.
 */
import { readFile } from 'node:fs/promises'

const workflowPath = '.github/workflows/cloudflare-preview.yml'
const source = await readFile(workflowPath, 'utf8')
const failures = []
const passes = []

function check(condition, message) {
  if (condition) passes.push(message)
  else failures.push(message)
}

function section(name, nextName) {
  const marker = `  ${name}:`
  const start = source.indexOf(marker)
  if (start < 0) throw new Error(`missing workflow job: ${name}`)
  const end = nextName ? source.indexOf(`  ${nextName}:`, start + marker.length) : -1
  if (nextName && end < 0) throw new Error(`missing next workflow job: ${nextName}`)
  return source.slice(start, end < 0 ? source.length : end)
}

const prValidation = section('pr-validation', 'trusted-preview-deploy')
const trustedDeploy = section('trusted-preview-deploy', 'cleanup')
const cleanup = section('cleanup')

for (const secret of [
  'secrets.',
  'CLOUDFLARE_API_TOKEN',
  'CLOUDFLARE_ACCOUNT_ID',
  'VITE_SUPABASE_PREVIEW_URL',
  'VITE_SUPABASE_PREVIEW_ANON_KEY',
]) {
  check(!prValidation.includes(secret), `PR validation does not reference ${secret}`)
}
check(!/^\s+environment:/m.test(prValidation), 'PR validation does not enter a secret-bearing environment')
check(!/pull_request_target/.test(source), 'workflow does not use pull_request_target')
check(/workflow_dispatch:\s*\n\s+inputs:/m.test(source), 'trusted preview deployment is manual')
check(
  /if: github\.event_name == 'workflow_dispatch' && github\.ref == 'refs\/heads\/main' && inputs\.confirm == 'PREVIEW'/.test(trustedDeploy),
  'preview deployment requires manual PREVIEW confirmation from main',
)
check(/ref: main/.test(trustedDeploy), 'preview deployment checks out trusted main')
check(/CLOUDFLARE_API_TOKEN:\s*\$\{\{\s*secrets\.CLOUDFLARE_API_TOKEN\s*\}\}/.test(trustedDeploy),
  'Cloudflare token is scoped to the trusted deployment job')
check(!/wrangler[^\n]*\bdeploy\b/.test(prValidation), 'PR validation cannot deploy a Worker')
check(/ref: main/.test(cleanup), 'legacy preview cleanup checks out trusted main')
check(!cleanup.includes('pull_request.head.sha'), 'cleanup never checks out PR source')
check(/permissions:\s*\n\s+contents:\s+read/m.test(source), 'workflow uses read-only repository permissions')
check(!source.includes('pull-requests: write'), 'workflow does not request pull-request write permission')

for (const message of passes) console.log(`PASS: ${message}`)
for (const message of failures) console.error(`FAIL: ${message}`)
console.log(`Cloudflare preview workflow guard: ${passes.length} PASS, ${failures.length} FAIL.`)
if (failures.length) process.exit(1)
