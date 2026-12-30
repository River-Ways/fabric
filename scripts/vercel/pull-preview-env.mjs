#!/usr/bin/env node
/**
 * Validate the two browser-safe Supabase Preview values injected by the
 * linked Vercel project through `vercel env run --environment=preview`.
 *
 * Vercel marks these project environment variables as sensitive and does not
 * return their plaintext values through its environment API after creation.
 * The build therefore receives the dedicated staging values directly from
 * GitHub Environment secrets; Production values are never read or mapped.
 * Values are written only to an ephemeral file (0600), never printed,
 * uploaded, or committed.
 */
import fs from 'node:fs'
import path from 'node:path'

const required = ['VITE_SUPABASE_URL', 'VITE_SUPABASE_ANON_KEY']
const outputPath = process.env.AVENIZE_PREVIEW_ENV_FILE ||
  path.join(process.env.RUNNER_TEMP || '/tmp', 'avenize-preview.env')

const values = new Map()
for (const name of required) {
  const value = (process.env[name] || '').trim()
  if (!value) {
    console.error('FAIL: The linked Vercel Preview environment is missing ' + name + '.')
    process.exit(1)
  }
  values.set(name, value)
}

const url = values.get('VITE_SUPABASE_URL')
const key = values.get('VITE_SUPABASE_ANON_KEY')
if (!/^https:\/\/[a-z0-9]{15,}\.supabase\.co$/.test(url)) {
  console.error('FAIL: Preview VITE_SUPABASE_URL has an invalid Supabase project URL shape.')
  process.exit(1)
}
if (!(/^sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}$/.test(key) || /^eyJ[A-Za-z0-9_-]{20,}\./.test(key))) {
  console.error('FAIL: Preview VITE_SUPABASE_ANON_KEY has an invalid publishable/anon key shape.')
  process.exit(1)
}

fs.mkdirSync(path.dirname(outputPath), { recursive: true })
const body = required.map((name) => name + '=' + JSON.stringify(values.get(name))).join('\n') + '\n'
fs.writeFileSync(outputPath, body, { mode: 0o600 })
fs.chmodSync(outputPath, 0o600)
console.log('PASS: Validated the two Vercel Preview build variables and wrote them to an ephemeral 0600 file. Values were not logged.')
