import { spawnSync } from 'node:child_process'

const required = ['CLOUDFLARE_API_TOKEN', 'CLOUDFLARE_ACCOUNT_ID', 'META_PIXEL_ID']
const missing = required.filter((name) => !process.env[name]?.trim())
if (missing.length) {
  console.error(`Cloudflare fallback deployment blocked; missing: ${missing.join(', ')}`)
  process.exit(1)
}

if (!/^\d{6,20}$/.test(process.env.META_PIXEL_ID ?? '')) {
  console.error('Cloudflare fallback deployment blocked; META_PIXEL_ID is malformed')
  process.exit(1)
}

if (process.env.PROMOTE !== 'PROMOTE') {
  console.error('Cloudflare is a manual fallback. Set PROMOTE=PROMOTE only after explicit production approval.')
  process.exit(1)
}

if (process.env.GITHUB_ACTIONS === 'true' && process.env.GITHUB_REF !== 'refs/heads/main') {
  console.error('Cloudflare production fallback may only run from refs/heads/main')
  process.exit(1)
}

const command = process.platform === 'win32' ? 'npx.cmd' : 'npx'
const result = spawnSync(command, ['--yes', 'wrangler@4.133.0', 'deploy', '--config', 'wrangler.jsonc', '--var', `META_PIXEL_ID:${process.env.META_PIXEL_ID}`], {
  stdio: 'inherit',
  shell: process.platform === 'win32',
})

if (result.error) {
  console.error('Cloudflare fallback deployment could not start:', result.error.message)
  process.exit(1)
}

process.exit(result.status ?? 1)
