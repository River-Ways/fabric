// Negative controls for scripts/verify-workflow-build-env.mjs
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'

const SCRIPT = 'scripts/verify-workflow-build-env.mjs'

function fixture(files) {
  const dir = mkdtempSync(join(tmpdir(), 'wf-'))
  for (const [name, body] of Object.entries(files)) writeFileSync(join(dir, name), body)
  return dir
}
const run = (dir) => spawnSync('node', [SCRIPT, '--dir', dir], { encoding: 'utf8' })

test('the repository is classified and consistent', () => {
  const r = spawnSync('node', [SCRIPT], { encoding: 'utf8' })
  assert.equal(r.status, 0, r.stderr + r.stdout)
})

test('an unclassified new build invocation is rejected', () => {
  const dir = fixture({ 'brand-new.yml': 'jobs:\n  x:\n    steps:\n      - run: npm run build\n' })
  const r = run(dir)
  assert.equal(r.status, 1)
  assert.match(r.stderr, /not classified/)
  rmSync(dir, { recursive: true, force: true })
})

test('a compile-only workflow without the opt-in is rejected', () => {
  const dir = fixture({ 'ci.yml': 'jobs:\n  x:\n    steps:\n      - run: npm run build\n' })
  const r = run(dir)
  assert.equal(r.status, 1)
  assert.match(r.stderr, /lacks VITE_ALLOW_PLACEHOLDER_SUPABASE/)
  rmSync(dir, { recursive: true, force: true })
})

test('a compile-only workflow that packages dist is rejected', () => {
  const dir = fixture({
    'ci.yml': 'jobs:\n  x:\n    steps:\n      - run: npm run build\n        env:\n          VITE_ALLOW_PLACEHOLDER_SUPABASE: 1\n      - run: tar -czf out.tar.gz dist\n',
  })
  const r = run(dir)
  assert.equal(r.status, 1)
  assert.match(r.stderr, /publishes\/packages\/signs/)
  rmSync(dir, { recursive: true, force: true })
})

test('an artifact workflow using the opt-in is rejected', () => {
  const dir = fixture({
    'release-provenance.yml': 'jobs:\n  x:\n    steps:\n      - run: npm run build\n        env:\n          VITE_ALLOW_PLACEHOLDER_SUPABASE: 1\n',
  })
  const r = run(dir)
  assert.equal(r.status, 1)
  assert.match(r.stderr, /must not use VITE_ALLOW_PLACEHOLDER_SUPABASE/)
  rmSync(dir, { recursive: true, force: true })
})

test('an artifact workflow without configuration is rejected', () => {
  const dir = fixture({ 'release-provenance.yml': 'jobs:\n  x:\n    steps:\n      - run: npm run build\n' })
  const r = run(dir)
  assert.equal(r.status, 1)
  assert.match(r.stderr, /lacks VITE_SUPABASE_URL/)
  rmSync(dir, { recursive: true, force: true })
})
