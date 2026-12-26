import { describe, expect, it } from 'vitest'
import { spawnSync } from 'node:child_process'
import { resolve } from 'node:path'
import { shouldBuildVercelPreview } from '../../scripts/vercel-preview-policy.mjs'

const root = process.cwd()
const ignoreScript = resolve(root, 'scripts/vercel-ignore-command.mjs')

describe('Vercel Preview-only deployment policy', () => {
  it('allows an open PR Preview on a non-main branch', () => {
    expect(shouldBuildVercelPreview({
      VERCEL_ENV: 'preview',
      VERCEL_GIT_COMMIT_REF: 'akinsify00511-cpu-patch-1',
      VERCEL_GIT_PULL_REQUEST_ID: '1079',
    })).toBe(true)
  })

  it.each([
    ['production deployment', { VERCEL_ENV: 'production', VERCEL_GIT_COMMIT_REF: 'main', VERCEL_GIT_PULL_REQUEST_ID: '' }],
    ['main preview', { VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'main', VERCEL_GIT_PULL_REQUEST_ID: '1079' }],
    ['branch without PR', { VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'feature/no-pr', VERCEL_GIT_PULL_REQUEST_ID: '' }],
    ['missing metadata', {}],
  ])('skips %s', (_label, env) => {
    expect(shouldBuildVercelPreview(env)).toBe(false)
  })

  it('uses Vercel exit codes correctly: 1 to build PR Preview, 0 to skip production', () => {
    const baseEnv = { ...process.env }
    const preview = spawnSync(process.execPath, [ignoreScript], {
      cwd: root,
      env: { ...baseEnv, VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'feature/pr', VERCEL_GIT_PULL_REQUEST_ID: '1079' },
      encoding: 'utf8',
    })
    const production = spawnSync(process.execPath, [ignoreScript], {
      cwd: root,
      env: { ...baseEnv, VERCEL_ENV: 'production', VERCEL_GIT_COMMIT_REF: 'main', VERCEL_GIT_PULL_REQUEST_ID: '' },
      encoding: 'utf8',
    })
    expect(preview.status).toBe(1)
    expect(production.status).toBe(0)
  })
})
