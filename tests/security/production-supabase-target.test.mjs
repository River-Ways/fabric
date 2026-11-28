import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
import {
  PRODUCTION_SUPABASE_URL,
  validateProductionSupabaseUrl,
} from '../../scripts/production-supabase-target.mjs'

test('accepts and canonicalizes only the configured Avenize production project', () => {
  assert.equal(validateProductionSupabaseUrl(PRODUCTION_SUPABASE_URL), PRODUCTION_SUPABASE_URL)
  assert.equal(validateProductionSupabaseUrl(PRODUCTION_SUPABASE_URL + '/'), PRODUCTION_SUPABASE_URL)
  assert.equal(validateProductionSupabaseUrl('HTTPS://KGSGQVATYLEETYQUFFYA.SUPABASE.CO:443/'), PRODUCTION_SUPABASE_URL)
})

test('rejects foreign, lookalike and non-HTTPS targets', () => {
  for (const value of [
    'http://kgsgqvatyleetyquffya.supabase.co',
    'https://attacker.example',
    'https://kgsgqvatyleetyquffya.supabase.co.attacker.example',
    'https://kgsgqvatyleetyquffya.supabase.co.evil',
    'https://kgsgqvatyleetyquffya.supabase.co.',
  ]) {
    assert.throws(() => validateProductionSupabaseUrl(value))
  }
})

test('rejects userinfo, non-default ports, paths, queries and fragments', () => {
  for (const value of [
    'https://user@kgsgqvatyleetyquffya.supabase.co',
    'https://user:secret@kgsgqvatyleetyquffya.supabase.co',
    'https://kgsgqvatyleetyquffya.supabase.co:8443',
    'https://kgsgqvatyleetyquffya.supabase.co/rest/v1',
    'https://kgsgqvatyleetyquffya.supabase.co?redirect=https://attacker.example',
    'https://kgsgqvatyleetyquffya.supabase.co#fragment',
    'https://kgsgqvatyleetyquffya.supabase.co:not-a-port',
  ]) {
    assert.throws(() => validateProductionSupabaseUrl(value))
  }
})

test('payment proof validates environment and discovered project URLs before using them', async () => {
  const source = await readFile(new URL('../../scripts/payment-production-proof.mjs', import.meta.url), 'utf8')
  assert.match(source, /validateProductionSupabaseUrl\(SUPABASE_URL\)/)
  assert.match(source, /validateProductionSupabaseUrl\(url\)/)
})
