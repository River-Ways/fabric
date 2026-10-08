import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'

const root = process.cwd()
const checks = []
const pass = label => checks.push({ label, ok: true })
const fail = label => checks.push({ label, ok: false })

const required = [
  'src/lib/businessPrimitiveRegistry.ts',
  'src/lib/businessObjectRuntime.ts',
  'src/lib/staffIdentity.ts',
  'tests/frontend/lib/businessPrimitiveDepth.test.ts',
  'tests/frontend/lib/staffIdentity.test.ts',
  'supabase/migrations/20261008103000_comment_attachments_and_mention_notifications.sql',
  'supabase/functions/campaign-send/index.ts',
]
for (const file of required) existsSync(join(root, file)) ? pass('artifact: ' + file) : fail('missing: ' + file)

const registry = readFileSync(join(root, 'src/lib/businessPrimitiveRegistry.ts'), 'utf8')
for (const primitive of ['person','organization','relationship','business_object','activity','business_event','timeline','ownership','attachment','search','ai_agent','business_context','provenance']) {
  registry.includes("'" + primitive + "'") ? pass('primitive: ' + primitive) : fail('primitive missing: ' + primitive)
}

const pagesRoot = join(root, 'src/pages')
const demoHits = []
for (const file of readdirSync(pagesRoot)) {
  if (!file.endsWith('.tsx')) continue
  if (/\bDEMO_[A-Z0-9_]+\b/.test(readFileSync(join(pagesRoot, file), 'utf8'))) demoHits.push(file)
}
demoHits.length ? fail('demo constants remain: ' + demoHits.join(', ')) : pass('no DEMO_* constants in production pages')

const comments = readFileSync(join(root, 'src/pages/CommentsAndTimeline.tsx'), 'utf8')
for (const token of ['comment_attachments', "storage.from('files')", 'setSelectedFiles', 'Mention someone']) {
  comments.includes(token) ? pass('comments: ' + token) : fail('comments missing: ' + token)
}

const searchPage = readFileSync(join(root, 'src/pages/SearchPage.tsx'), 'utf8')
for (const token of ['getSearchSuggestions','handleKeyDown','recent_searches']) {
  searchPage.includes(token) ? pass('search: ' + token) : fail('search missing: ' + token)
}

const exportPage = readFileSync(join(root, 'src/pages/DataExport.tsx'), 'utf8')
for (const token of ['downloadFile','export-business-data','createSignedUrl']) {
  exportPage.includes(token) ? pass('export: ' + token) : fail('export missing: ' + token)
}

const campaignPage = readFileSync(join(root, 'src/pages/Campaigns.tsx'), 'utf8')
campaignPage.includes("functions.invoke('campaign-send'") ? pass('campaign delivery wiring') : fail('campaign delivery wiring missing')
campaignPage.includes('Coming Soon') ? fail('stale Campaigns Coming Soon copy') : pass('no stale Campaigns Coming Soon copy')

const failures = checks.filter(x => !x.ok)
for (const check of checks) console.log((check.ok ? 'PASS: ' : 'FAIL: ') + check.label)
if (failures.length) {
  console.error('\nAvenize codebase closure gate FAILED: ' + failures.length + ' check(s)')
  process.exit(1)
}
console.log('\nAvenize codebase closure gate PASSED.')
