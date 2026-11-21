import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const root = process.cwd()
const productionWorkflow = readFileSync(
  resolve(root, '.github/workflows/cloudflare-production.yml'),
  'utf8',
)
const verifier = readFileSync(
  resolve(root, 'scripts/verify-cloudflare-production.mjs'),
  'utf8',
)

describe('Cloudflare production Worker identity contract', () => {
  it('declares the canonical fabric Worker in the production summary', () => {
    expect(productionWorkflow).toContain('- Worker: `fabric` (`wrangler.jsonc`)')
  })

  it('checks the exact summary marker without a double-escaped word boundary', () => {
    expect(verifier).toContain("cfProduction?.includes('- Worker: `fabric` (`wrangler.jsonc`)')")
    expect(verifier).not.toContain('\\\\bfabric\\\\b')
  })
})
