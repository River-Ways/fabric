import test from 'node:test'
import assert from 'node:assert/strict'
import { evaluateProbeResponse, runCommand } from '../../scripts/lib/live-probe.mjs'

test('accepts a response only when status, required headers, and body directives match', async () => {
  const response = new Response('meta-pixel-id /marketing-consent.js', {
    status: 200,
    headers: { 'content-type': 'text/html', 'cache-control': 'no-store' },
  })
  const result = await evaluateProbeResponse(response, {
    status: 200,
    headers: { 'content-type': /text\\/html/i, 'cache-control': /no-store/i },
    bodyIncludes: ['meta-pixel-id', '/marketing-consent.js'],
  })
  assert.deepEqual(result, { ok: true, external: false, reason: null })
})

test('classifies a Cloudflare challenge separately from an application failure', async () => {
  const response = new Response('challenge', {
    status: 403,
    headers: { 'cf-mitigated': 'challenge' },
  })
  const result = await evaluateProbeResponse(response, { status: 200 })
  assert.deepEqual(result, { ok: false, external: true, reason: 'expected HTTP 200, received 403' })
})

test('rejects a missing required security header', async () => {
  const response = new Response('ok', { status: 200 })
  const result = await evaluateProbeResponse(response, {
    status: 200,
    headers: { 'strict-transport-security': /max-age=63072000/i },
  })
  assert.deepEqual(result, { ok: false, external: false, reason: 'header strict-transport-security missing or incorrect' })
})

test('captures child-process stdout and stderr while preserving the exit code', async () => {
  const result = await runCommand(process.execPath, [
    '-e',
    'process.stdout.write("probe-out"); process.stderr.write("probe-err"); process.exitCode = 2',
  ])
  assert.deepEqual(result, { code: 2, stdout: 'probe-out', stderr: 'probe-err' })
})
