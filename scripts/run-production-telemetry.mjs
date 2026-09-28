import { spawnSync } from 'node:child_process'

const command = process.platform === 'win32' ? 'npx.cmd' : 'npx'
const result = spawnSync(command, ['playwright', 'test', 'tests/ux/production-telemetry.spec.ts', '--project=chromium'], {
  stdio: 'inherit',
  env: { ...process.env, PRODUCTION_E2E: '1' },
})

if (result.error) {
  console.error(result.error)
  process.exit(1)
}

process.exit(result.status ?? 1)
