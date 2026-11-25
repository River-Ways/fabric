import { describe, it, expect } from 'vitest'
import { readFileSync, existsSync } from 'node:fs'
import { resolve } from 'node:path'

// Cloudflare rollback readiness contract.
//
// WHY THIS EXISTS
// `wrangler rollback [version-id]` needs a version id to roll back TO, and the
// production workflow never recorded one — so in an incident "roll back" had no
// target. The capture step fixes that, but its POSITION is the whole point: it
// must run BEFORE the deploy. After the deploy, "the current version" is
// already the new (possibly broken) one, so a capture placed after would record
// the wrong version and silently produce a rollback that does nothing.
//
// That mistake is easy to make and invisible — the workflow still runs, the
// record still fills in, and only an incident reveals the target was wrong.
// These assertions pin the ordering and the supporting facts.

const ROOT = resolve(__dirname, '../../..')
const WORKFLOW = resolve(ROOT, '.github/workflows/cloudflare-production.yml')
const SCRIPT = resolve(ROOT, 'scripts/capture-rollback-target.mjs')
const RUNBOOK = resolve(ROOT, 'docs/operations/RELEASE_RECOVERY_RUNBOOK_CLOUDFLARE.md')

const workflow = readFileSync(WORKFLOW, 'utf8')
const script = readFileSync(SCRIPT, 'utf8')

describe('Cloudflare rollback readiness', () => {
  it('the capture step exists in the production workflow', () => {
    expect(workflow).toContain('Capture rollback target')
    expect(workflow).toContain('scripts/capture-rollback-target.mjs')
  })

  it('the capture runs BEFORE the deploy, never after', () => {
    const iCapture = workflow.indexOf('Capture rollback target')
    const iDeploy = workflow.indexOf('Build and deploy to Cloudflare')
    expect(iCapture).toBeGreaterThan(-1)
    expect(iDeploy).toBeGreaterThan(-1)
    expect(
      iCapture,
      'the rollback target must be captured while the PREVIOUS version is still current',
    ).toBeLessThan(iDeploy)
  })

  it('the capture cannot block a ready deploy', () => {
    // A missing rollback target degrades recovery; it does not justify failing
    // a deploy that is otherwise ready. Recorded as degraded, not as success.
    // The step body follows the name, so read forward from it.
    const start = workflow.indexOf('Capture rollback target')
    const block = workflow.slice(start, start + 500)
    expect(block).toContain('continue-on-error: true')
  })

  it('the capture script is read-only against Cloudflare', () => {
    // It may read deployments; it must never deploy, roll back or publish.
    expect(script).toContain("'deployments'")
    for (const forbidden of ['rollback', 'deploy ', 'versions deploy', 'publish']) {
      expect(script).not.toMatch(new RegExp(`run\\(\\[[^\\]]*${forbidden}`))
    }
  })

  it('a failed capture preserves the last known-good target', () => {
    // The value that matters in an incident is the most recent one that WAS
    // captured. A failed capture must not erase it.
    expect(script).toContain('last_known_good_version_id')
    expect(script).toContain('find((e) => e.previous_version_id)')
  })

  it('a corrupt record is preserved rather than overwritten', () => {
    expect(script).toContain('corrupt-')
  })

  it('the record file is bounded so it stays reviewable', () => {
    expect(script).toMatch(/entries\.length > \d+/)
  })

  it('the pinned wrangler version is the one the deploy uses', () => {
    const pkg = JSON.parse(readFileSync(resolve(ROOT, 'package.json'), 'utf8'))
    const deploy = pkg.scripts['deploy:cloudflare']
    const pin = /wrangler@([0-9.]+)/.exec(deploy)?.[1]
    expect(pin, 'deploy:cloudflare must pin an explicit wrangler version').toBeTruthy()
    expect(script).toContain(`wrangler@${pin}`)
  })

  it('the live verifier confirms deployed commit identity (R4)', () => {
    // Status and header checks cannot tell "production runs the promoted
    // commit" from "production runs something else and answers 200".
    const verifier = readFileSync(resolve(ROOT, 'scripts/verify-cloudflare-production.mjs'), 'utf8')
    expect(verifier).toContain('Deployed commit identity')
    expect(verifier).toContain('EXPECTED_DEPLOY_SHA')
    // It must NOT compare content-hashed bundle names: the bundle embeds
    // VITE_GIT_SHA, so the same source hashes differently per commit. Asserting
    // the reasoning is recorded prevents a future edit from "simplifying" back
    // to a hash comparison that fails on every correct deploy.
    expect(verifier).toContain('VITE_GIT_SHA')
    expect(verifier).toMatch(/different bytes|different chunk name/)
  })

  it('the runbook exists and states the rollback command', () => {
    expect(existsSync(RUNBOOK)).toBe(true)
    const runbook = readFileSync(RUNBOOK, 'utf8')
    expect(runbook).toContain('wrangler rollback')
    expect(runbook.toLowerCase()).toContain('unrehearsed')
  })
})
