import { describe, expect, it } from 'vitest'
import { spawnSync } from 'node:child_process'
import { resolve } from 'node:path'

const command = resolve(process.cwd(), 'scripts/vercel-ignore-command.mjs')

function runVercelIgnore(env: Record<string, string>) {
  return spawnSync(process.execPath, [command], {
    encoding: 'utf8',
    env: { ...process.env, ...env },
  })
}

describe('Vercel Preview-only deployment policy', () => {
  it('permits a non-main pull-request Preview build', () => {
    const result = runVercelIgnore({
      VERCEL_ENV: 'preview',
      VERCEL_GIT_COMMIT_REF: 'fix/example',
      VERCEL_GIT_PULL_REQUEST_ID: '1243',
    })
    expect(result.status).toBe(1)
    expect(result.stdout).toContain('Vercel Preview permitted')
  })

  it('skips production deployments', () => {
    const result = runVercelIgnore({
      VERCEL_ENV: 'production',
      VERCEL_GIT_COMMIT_REF: 'main',
      VERCEL_GIT_PULL_REQUEST_ID: '',
    })
    expect(result.status).toBe(0)
  })

  it('skips main even if Vercel labels the build as Preview', () => {
    const result = runVercelIgnore({
      VERCEL_ENV: 'preview',
      VERCEL_GIT_COMMIT_REF: 'main',
      VERCEL_GIT_PULL_REQUEST_ID: '1243',
    })
    expect(result.status).toBe(0)
  })

  it('fails closed when the Preview is not associated with a pull request', () => {
    const result = runVercelIgnore({
      VERCEL_ENV: 'preview',
      VERCEL_GIT_COMMIT_REF: 'feature/unreviewed',
      VERCEL_GIT_PULL_REQUEST_ID: '',
    })
    expect(result.status).toBe(0)
  })

  it('fails closed when Vercel context is missing', () => {
    const result = runVercelIgnore({
      VERCEL_ENV: '',
      VERCEL_GIT_COMMIT_REF: '',
      VERCEL_GIT_PULL_REQUEST_ID: '',
    })
    expect(result.status).toBe(0)
  })
})
