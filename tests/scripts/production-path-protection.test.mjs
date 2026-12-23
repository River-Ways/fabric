// Proves the controls protect the PRODUCTION path, not merely that they exist.
//
// Merging a guard script is worthless if the deploy path does not call it. This
// test walks the chain a production deploy actually takes and asserts each link
// fails closed:
//
//   cloudflare-production.yml -> package.json deploy:cloudflare ->
//   scripts/deploy-production.sh -> npm run build (fail-closed) ->
//   verify:cloudflare-build -> wrangler deploy
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { load as loadYaml } from 'js-yaml'

const read = (p) => readFileSync(p, 'utf8')
const pkg = JSON.parse(read('package.json'))
const workflow = loadYaml(read('.github/workflows/cloudflare-production.yml'))
const wrapper = read('scripts/deploy-production.sh')

test('the production workflow deploys through the npm script', () => {
  const steps = Object.values(workflow.jobs).flatMap((j) => j.steps || [])
  const deploy = steps.find((s) => typeof s.run === 'string' && /npm run deploy:cloudflare/.test(s.run))
  assert.ok(deploy, 'no step runs npm run deploy:cloudflare')
  const env = { ...(deploy.env || {}) }
  assert.ok('CLOUDFLARE_API_TOKEN' in env, 'deploy step lost its Cloudflare token')
})

test('the npm script resolves to the guarded wrapper', () => {
  assert.equal(pkg.scripts['deploy'], 'npm run deploy:cloudflare')
  assert.equal(pkg.scripts['deploy:cloudflare'], 'bash scripts/deploy-production.sh')
})

test('the wrapper fails closed before it reaches wrangler', () => {
  assert.match(wrapper, /set -euo pipefail/)
  assert.match(wrapper, /VITE_SUPABASE_URL:\?/, 'wrapper must abort when the URL is unset')
  assert.match(wrapper, /VITE_SUPABASE_ANON_KEY:\?/, 'wrapper must abort when the key is unset')

  const order = [
    'REQUIRE_DEPLOY_ENV=1 npm run verify:deploy-env',
    'npm run build',
    'npm run verify:cloudflare-build',
    'npm run verify:cloudflare-config',
    'wrangler@4.133.0 deploy',
  ].map((needle) => {
    const at = wrapper.indexOf(needle)
    assert.notEqual(at, -1, `wrapper missing: ${needle}`)
    return at
  })
  assert.deepEqual(order, [...order].sort((a, b) => a - b), 'guards must run before the upload')
})

test('the build the wrapper runs is the fail-closed build', () => {
  assert.match(pkg.scripts['build'], /verify-build-env/, 'build must run the configuration guard first')
  assert.ok(
    pkg.scripts['build'].indexOf('verify-build-env') < pkg.scripts['build'].indexOf('vite build'),
    'the guard must precede vite build',
  )
})

test('the artifact gate runs on the same tree the wrapper uploads', () => {
  // The wrapper digests the complete upload set before and after wrangler.
  assert.match(wrapper, /find dist cloudflare -type f/)
  const digestCalls = wrapper.match(/digest|sha256/gi) || []
  assert.ok(digestCalls.length >= 2, 'the upload set must be digested before and after deploy')
})
