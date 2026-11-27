import { spawnSync } from 'node:child_process'

const run = (command, args, extraEnv = {}) => {
  const result = spawnSync(command, args, {
    stdio: 'inherit',
    env: { ...process.env, PRODUCTION_E2E: '1', ...extraEnv },
  })
  if (result.error) {
    console.error(result.error)
    return 1
  }
  return result.status ?? 1
}

const productionBaseURL = process.env.PLAYWRIGHT_BASE_URL?.trim() || 'https://app.avenize.com'

const shellResult = run(process.platform === 'win32' ? 'bash.exe' : 'bash', ['scripts/e2e-production.sh'], {
  APP_URL: process.env.APP_URL?.trim() || productionBaseURL,
})
if (shellResult !== 0) {
  console.error('\nRESULT: PRODUCTION AUTH/FUNNEL GATE BLOCKED\n')
  process.exit(shellResult)
}

const command = process.platform === 'win32' ? 'npx.cmd' : 'npx'
// The minimized live-chat dock is a launch-critical surface that the funnel
// spec above never touches, so it is asserted in the same run under the same
// credential contract. Both specs skip (not pass) without credentials.
const browserResult = run(
  command,
  [
    'playwright', 'test',
    'tests/ux/production-auth-funnel.spec.ts',
    'tests/ux/live-chat-dock.spec.ts',
    '--project=chromium',
  ],
  { PLAYWRIGHT_BASE_URL: productionBaseURL },
)

if (browserResult !== 0) {
  console.error('\nRESULT: PRODUCTION AUTH/FUNNEL GATE BLOCKED\n')
  process.exit(browserResult)
}

console.log('\nRESULT: PRODUCTION AUTH/FUNNEL GATE PASSED\n')
