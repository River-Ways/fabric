import { afterEach, describe, expect, it } from 'vitest'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import {
  bundleProblems,
  inspectBundle,
  isPublishableAnonKey,
  isServiceRoleKey,
  legacyJwtProjectRef,
} from '../../scripts/lib/bundle-env.mjs'

const tempDirs: string[] = []

function runDeployPreflight(env: Record<string, string>) {
  return spawnSync(process.execPath, ['scripts/verify-deploy-env.mjs'], {
    cwd: process.cwd(),
    encoding: 'utf8',
    env: { ...process.env, REQUIRE_DEPLOY_ENV: '1', ...env },
  })
}

function jwt(role: string, ref = 'abcdefghijklmnop') {
  const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString('base64url')
  return [
    encode({ alg: 'HS256', typ: 'JWT' }),
    encode({ iss: 'supabase', ref, role }),
    'signature',
  ].join('.')
}

function bundleWith(key: string) {
  const dir = mkdtempSync(join(tmpdir(), 'avenize-bundle-env-'))
  tempDirs.push(dir)
  writeFileSync(
    join(dir, 'app.js'),
    `const url = "https://abcdefghijklmnop.supabase.co"; const key = "${key}";`,
  )
  return dir
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) rmSync(dir, { recursive: true, force: true })
})

describe('Supabase deploy environment preflight', () => {
  it('accepts the modern publishable key', () => {
    const result = runDeployPreflight({
      VITE_SUPABASE_URL: 'https://abcdefghijklmnop.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_1234567890abcdef',
    })
    expect(result.status).toBe(0)
    expect(result.stdout).toContain('Supabase publishable client key')
  })

  it('accepts the legacy anon key as a migration fallback', () => {
    const result = runDeployPreflight({
      VITE_SUPABASE_URL: 'https://abcdefghijklmnop.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: '',
      VITE_SUPABASE_ANON_KEY: jwt('anon'),
    })
    expect(result.status).toBe(0)
  })

  it('rejects a server-only key in either client-key slot', () => {
    const result = runDeployPreflight({
      VITE_SUPABASE_URL: 'https://abcdefghijklmnop.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_1234567890abcdef',
    })
    expect(result.status).toBe(1)
    expect(result.stderr).toContain('server-only')
  })

  it('rejects a legacy anon JWT belonging to a different project', () => {
    const result = runDeployPreflight({
      VITE_SUPABASE_URL: 'https://abcdefghijklmnop.supabase.co',
      VITE_SUPABASE_ANON_KEY: jwt('anon', 'ponmlkjihgfedcba'),
    })
    expect(result.status).toBe(1)
    expect(result.stderr).toContain('different Supabase project')
  })
})

describe('Supabase client bundle key verification', () => {
  it('accepts modern publishable keys', () => {
    expect(isPublishableAnonKey('sb_publishable_1234567890abcdef')).toBe(true)
    expect(isServiceRoleKey('sb_publishable_1234567890abcdef')).toBe(false)
  })

  it('accepts a legacy JWT only when its decoded payload identifies the anon role', () => {
    const key = jwt('anon')
    expect(isPublishableAnonKey(key)).toBe(true)
    expect(isServiceRoleKey(key)).toBe(false)
    expect(legacyJwtProjectRef(key)).toBe('abcdefghijklmnop')
  })

  it('rejects service-role JWTs and modern secret keys', () => {
    expect(isPublishableAnonKey(jwt('service_role'))).toBe(false)
    expect(isServiceRoleKey(jwt('service_role'))).toBe(true)
    expect(isServiceRoleKey('sb_secret_1234567890abcdef')).toBe(true)
  })

  it('recognizes a legacy anon JWT in the built bundle and matches its project ref', () => {
    const result = inspectBundle(bundleWith(jwt('anon')))
    expect(result.ok).toBe(true)
    if (!result.ok) return
    expect(result.sawKey).toBe(true)
    expect(result.serviceRoleKeyPresent).toBe(false)
    expect(bundleProblems(result)).toEqual([])
  })

  it('fails closed when a service-role credential is embedded in the bundle', () => {
    const result = inspectBundle(bundleWith(jwt('service_role')))
    expect(result.ok).toBe(true)
    if (!result.ok) return
    expect(result.sawKey).toBe(false)
    expect(result.serviceRoleKeyPresent).toBe(true)
    expect(bundleProblems(result)).toContain(
      'a service_role JWT or sb_secret_ key was found in the client bundle — never ship server credentials',
    )
  })

  it('rejects a legacy anon JWT for a different project', () => {
    const result = inspectBundle(bundleWith(jwt('anon', 'ponmlkjihgfedcba')))
    expect(result.ok).toBe(true)
    if (!result.ok) return
    expect(bundleProblems(result)).toContain(
      'legacy anon JWT project ref does not match the embedded Supabase project URL',
    )
  })
})
