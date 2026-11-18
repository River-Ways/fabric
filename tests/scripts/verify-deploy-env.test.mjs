import { describe, expect, it } from 'vitest'
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { resolve } from 'node:path'

const script = resolve(fileURLToPath(new URL('.', import.meta.url)), '../../scripts/verify-deploy-env.mjs')

function run(values) {
  const env = {
    ...process.env,
    REQUIRE_DEPLOY_ENV: '1',
    DEPLOY_ENV: '',
    VITE_SUPABASE_URL: '',
    VITE_SUPABASE_ANON_KEY: '',
    VITE_SUPABASE_PREVIEW_URL: '',
    VITE_SUPABASE_PREVIEW_ANON_KEY: '',
    VITE_SUPABASE_PRODUCTION_URL: '',
    ...values,
  }
  return spawnSync(process.execPath, [script], { env, encoding: 'utf8' })
}

describe('deploy environment isolation', () => {
  it('accepts valid production Supabase settings', () => {
    const result = run({
      VITE_SUPABASE_URL: 'https://productionproject123456.supabase.co',
      VITE_SUPABASE_ANON_KEY: 'sb_publishable_productionkey123456',
    })
    expect(result.status).toBe(0)
  })

  it('fails a preview when dedicated preview secrets are missing', () => {
    const result = run({ DEPLOY_ENV: 'preview' })
    expect(result.status).toBe(1)
    expect(result.stderr).toContain('VITE_SUPABASE_PREVIEW_URL')
  })

  it('rejects a preview that points at the production Supabase project', () => {
    const url = 'https://productionproject123456.supabase.co'
    const key = 'sb_publishable_productionkey123456'
    const result = run({
      DEPLOY_ENV: 'preview',
      VITE_SUPABASE_PREVIEW_URL: url,
      VITE_SUPABASE_PREVIEW_ANON_KEY: key,
      VITE_SUPABASE_PRODUCTION_URL: url,
      VITE_SUPABASE_URL: url,
      VITE_SUPABASE_ANON_KEY: key,
    })
    expect(result.status).toBe(1)
    expect(result.stderr).toContain('must not equal the production Supabase URL')
  })

  it('accepts a distinct preview project mapped to the Vite build variables', () => {
    const previewUrl = 'https://previewproject123456.supabase.co'
    const previewKey = 'sb_publishable_previewkey123456'
    const result = run({
      DEPLOY_ENV: 'preview',
      VITE_SUPABASE_PREVIEW_URL: previewUrl,
      VITE_SUPABASE_PREVIEW_ANON_KEY: previewKey,
      VITE_SUPABASE_PRODUCTION_URL: 'https://productionproject123456.supabase.co',
      VITE_SUPABASE_URL: previewUrl,
      VITE_SUPABASE_ANON_KEY: previewKey,
    })
    expect(result.status).toBe(0)
  })
})
