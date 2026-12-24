#!/usr/bin/env node
/**
 * Deploy the Cloudflare Worker with the same public Meta Pixel ID that was
 * inlined into the Vite app bundle. This keeps static marketing pages and the
 * SPA on one configured Pixel without committing the ID to source control.
 */
import { spawnSync } from 'node:child_process'

const pixelId = (process.env.META_PIXEL_ID ?? '').trim()
if (!/^\d{5,20}$/.test(pixelId)) {
  console.error('META_PIXEL_ID is missing or malformed. Configure the same verified Pixel ID in the GitHub deployment environment; no Worker deployment was attempted.')
  process.exit(1)
}

console.log('Deploying Cloudflare Worker with the consent-gated Meta Pixel binding.')
const result = spawnSync(
  'npx',
  ['--yes', 'wrangler@4.133.0', 'deploy', '--config', 'wrangler.jsonc', '--var', `META_PIXEL_ID:${pixelId}`],
  { stdio: 'inherit', shell: process.platform === 'win32' },
)

if (result.error) {
  console.error(result.error.message)
  process.exit(1)
}
process.exit(result.status ?? 1)
