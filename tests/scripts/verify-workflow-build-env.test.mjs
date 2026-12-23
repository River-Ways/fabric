// Negative controls for scripts/verify-workflow-build-env.mjs
//
// The defect this file exists for: the guard once passed a workflow whose build
// step lacked the opt-in, because the opt-in appeared on a different step. Every
// "different step" case below is a control against that regression.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'

const SCRIPT = 'scripts/verify-workflow-build-env.mjs'

function run(files) {
  const dir = mkdtempSync(join(tmpdir(), 'wf-'))
  for (const [name, body] of Object.entries(files)) writeFileSync(join(dir, name), body)
  const r = spawnSync('node', [SCRIPT, '--dir', dir], { encoding: 'utf8' })
  rmSync(dir, { recursive: true, force: true })
  return r
}

test('the repository is classified and consistent', () => {
  const r = spawnSync('node', [SCRIPT], { encoding: 'utf8' })
  assert.equal(r.status, 0, r.stderr + r.stdout)
})

test('an unclassified new build invocation is rejected', () => {
  const r = run({ 'brand-new.yml': 'jobs:\n  a:\n    steps:\n      - run: npm run build\n' })
  assert.equal(r.status, 1)
  assert.match(r.stderr, /not classified/)
})

test('C-1 CONTROL: the opt-in on a different step does not satisfy the build step', () => {
  const r = run({
    'ci.yml': [
      'jobs:',
      '  a:',
      '    steps:',
      '      - name: configure',
      '        run: echo configuring',
      '        env:',
      "          VITE_ALLOW_PLACEHOLDER_SUPABASE: '1'",
      '      - name: build',
      '        run: npm run build',
      '',
    ].join('\n'),
  })
  assert.equal(r.status, 1, r.stdout)
  assert.match(r.stderr, /lacks VITE_ALLOW_PLACEHOLDER_SUPABASE in its own env/)
})

test('C-1 CONTROL: configuration on a different step does not satisfy an artifact build', () => {
  const r = run({
    'release-provenance.yml': [
      'jobs:',
      '  a:',
      '    steps:',
      '      - name: checkout-ish',
      '        run: echo hi',
      '        env:',
      '          VITE_SUPABASE_URL: ${{ secrets.VITE_SUPABASE_URL }}',
      '      - name: build',
      '        run: npm run build',
      '',
    ].join('\n'),
  })
  assert.equal(r.status, 1, r.stdout)
  assert.match(r.stderr, /lacks VITE_SUPABASE_URL in its own env/)
})

test('job-level or workflow-level env does satisfy the invocation', () => {
  const r = run({
    'ci.yml': [
      'env:',
      "  VITE_ALLOW_PLACEHOLDER_SUPABASE: '1'",
      'jobs:',
      '  a:',
      '    steps:',
      '      - run: npm run build',
      '',
    ].join('\n'),
  })
  assert.equal(r.status, 0, r.stderr)
})

test('a build inside an action script input is inspected', () => {
  const r = run({
    'mobile-maestro-certification.yml': [
      'jobs:',
      '  a:',
      '    steps:',
      '      - uses: reactivecircus/android-emulator-runner@v2',
      '        with:',
      '          script: |',
      '            npm run build',
      '',
    ].join('\n'),
  })
  assert.equal(r.status, 1, r.stdout)
  assert.match(r.stderr, /lacks VITE_SUPABASE_URL in its own env/)
})

test('a compile-only workflow that packages dist is rejected', () => {
  const r = run({
    'ci.yml': [
      'jobs:',
      '  a:',
      '    steps:',
      '      - run: npm run build',
      '        env:',
      "          VITE_ALLOW_PLACEHOLDER_SUPABASE: '1'",
      '      - run: tar -czf out.tar.gz dist',
      '',
    ].join('\n'),
  })
  assert.equal(r.status, 1)
  assert.match(r.stderr, /publishes\/packages\/signs/)
})

test('an artifact invocation carrying the opt-in is rejected', () => {
  const r = run({
    'release-provenance.yml': [
      'jobs:',
      '  a:',
      '    steps:',
      '      - run: npm run build',
      '        env:',
      "          VITE_ALLOW_PLACEHOLDER_SUPABASE: '1'",
      '',
    ].join('\n'),
  })
  assert.equal(r.status, 1)
  assert.match(r.stderr, /must not carry VITE_ALLOW_PLACEHOLDER_SUPABASE/)
})
