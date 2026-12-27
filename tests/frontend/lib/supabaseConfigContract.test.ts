import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('Supabase client configuration contract', () => {
  const source = readFileSync('src/lib/supabase.ts', 'utf8')

  it('never substitutes a placeholder endpoint or key', () => {
    expect(source).not.toContain('placeholder.supabase.co')
    expect(source).not.toContain('placeholder-anon-key')
    expect(source).toContain('createClient(\n  supabaseUrl,\n  supabaseAnonKey,')
  })

  it('fails immediately when either required build-time value is absent', () => {
    expect(source).toContain('if (!isSupabaseConfigured)')
    expect(source).toContain('throw new Error(')
    expect(source).toContain('VITE_SUPABASE_URL')
    expect(source).toContain('VITE_SUPABASE_ANON_KEY')
  })
})
