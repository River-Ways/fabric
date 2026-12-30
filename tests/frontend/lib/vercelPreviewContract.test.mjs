import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { shouldBuildPreview } from '../../../scripts/vercel-ignore-command.mjs'

const read = (path) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Vercel Preview deployment contract', () => {
  it('keeps the production branch disabled and prevents automatic aliases', () => {
    const config = JSON.parse(read('vercel.json'))
    expect(config.git.deploymentEnabled.main).toBe(false)
    expect(config.github.autoAlias).toBe(false)
  })

  it('requires isolated deploy environment and built-artifact verification', () => {
    const config = JSON.parse(read('vercel.json'))
    expect(config.ignoreCommand).toBe('node scripts/vercel-ignore-command.mjs')
    expect(config.buildCommand).toContain('REQUIRE_DEPLOY_ENV=1')
    expect(config.buildCommand).toContain('verify:deploy-env')
    expect(config.buildCommand).toContain('verify:vercel-build')
  })

  it('builds code-bearing non-main branches but skips docs-only changes', () => {
    expect(shouldBuildPreview('main', ['src/App.tsx'])).toBe(false)
    expect(shouldBuildPreview('fix/preview-check', ['src/App.tsx'])).toBe(true)
    expect(shouldBuildPreview('fix/preview-check', ['docs/readme.md', 'tests/example.test.ts', '.github/workflows/ci.yml'])).toBe(false)
    expect(shouldBuildPreview('fix/preview-check', [])).toBe(false)
  })

  it('fails open when Git history is unavailable so a required Preview is not silently skipped', () => {
    expect(shouldBuildPreview('integration/avenize-master-workstream-20261228', null)).toBe(true)
  })
})
