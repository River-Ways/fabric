import { loadEnv } from 'vite'

const env = loadEnv('preview', process.cwd(), 'VITE_')
const url = env.VITE_SUPABASE_URL
const key = env.VITE_SUPABASE_ANON_KEY
const expectedHost = 'dirvyyngmsmphtgvkjoh.supabase.co'

if (!url || !key) {
  console.error('Preview Supabase configuration is missing from .env.preview.')
  process.exit(1)
}

let parsed
try {
  parsed = new URL(url)
} catch {
  console.error('Preview Supabase URL is malformed.')
  process.exit(1)
}
if (parsed.protocol !== 'https:' || parsed.hostname !== expectedHost) {
  console.error(`Preview must use the staging Supabase project (${expectedHost}), not ${parsed.host}.`)
  process.exit(1)
}

const response = await fetch(`${url.replace(/\/$/, '')}/rest/v1/rpc/get_public_booking_catalog`, {
  method: 'POST',
  headers: {
    apikey: key,
    Authorization: `Bearer ${key}`,
    'Content-Type': 'application/json',
  },
  body: JSON.stringify({ p_business_slug: '__avenize_preview_schema_probe__' }),
})
const body = await response.json().catch(() => ({}))
const expectedMissingSlug = response.status === 400 &&
  (body.code === '22023' || /booking page not found/i.test(body.message || ''))

if (!response.ok && !expectedMissingSlug) {
  console.error(
    `Preview staging schema is not ready (HTTP ${response.status}, code ${body.code || 'unknown'}). ` +
    'Apply and verify the current migration chain before publishing a public preview.'
  )
  process.exit(1)
}

console.log('Preview staging schema is reachable through the public booking RPC.')
