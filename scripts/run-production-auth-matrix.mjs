import { spawnSync } from 'node:child_process'

const baseURL = process.env.PLAYWRIGHT_BASE_URL?.trim() || 'https://app.avenize.com'
const command = process.platform === 'win32' ? 'npx.cmd' : 'npx'
const result = spawnSync(command, ['playwright', 'test', 'tests/ux/auth-matrix.spec.ts'], {
  stdio: 'inherit',
  env: { ...process.env, PLAYWRIGHT_BASE_URL: baseURL },
})

if (result.error) {
  console.error(result.error)
  process.exit(1)
}

process.exit(result.status ?? 1)
