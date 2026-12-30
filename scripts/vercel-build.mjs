#!/usr/bin/env node
import { spawnSync } from 'node:child_process'
import { shouldBuildVercelPreview } from './vercel-preview-policy.mjs'

if (!shouldBuildVercelPreview(process.env)) {
  console.error('Refusing Vercel build: only an identified pull-request Preview is allowed.')
  process.exit(1)
}

// The Vercel Amazon Linux build image lacks the Playwright Chromium runtime
// libraries. Install them in this ephemeral Preview container only.
const install = spawnSync('dnf', ['install', '-y', 'nspr', 'nss'], { stdio: 'inherit' })
if (install.error || install.status !== 0) {
  console.error('Could not install Playwright Chromium runtime libraries (nspr, nss) in the Vercel Preview build image.')
  process.exit(1)
}

const build = spawnSync('npm', ['run', 'build'], { stdio: 'inherit', env: process.env })
if (build.error) {
  console.error(build.error.message)
  process.exit(1)
}
process.exit(build.status ?? 1)
