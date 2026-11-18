#!/usr/bin/env node
import { spawnSync } from 'node:child_process'

const TEST_SUPABASE_URL = 'https://example.supabase.co'
const TEST_SUPABASE_KEY = 'ci-test-key'
const env = { ...process.env }

// Unit tests must never inherit production Supabase or database credentials
// from Cloudflare's production build environment. Runtime builds keep the
// parent environment; only the Vitest child receives these placeholders.
env.VITE_SUPABASE_URL = TEST_SUPABASE_URL
env.VITE_SUPABASE_ANON_KEY = TEST_SUPABASE_KEY
env.SUPABASE_URL = TEST_SUPABASE_URL

for (const name of [
  'SUPABASE_KEY',
  'SUPABASE_ANON_KEY',
  'SUPABASE_SERVICE_ROLE_KEY',
  'SUPABASE_SECRET_KEY',
  'SUPABASE_DB_URL',
  'DATABASE_URL',
  'POSTGRES_URL',
  'PGHOST',
  'PGPORT',
  'PGUSER',
  'PGPASSWORD',
  'PGDATABASE',
]) {
  delete env[name]
}

function selftest() {
  const isolated =
    env.VITE_SUPABASE_URL === TEST_SUPABASE_URL &&
    env.VITE_SUPABASE_ANON_KEY === TEST_SUPABASE_KEY &&
    env.SUPABASE_URL === TEST_SUPABASE_URL &&
    [
      'SUPABASE_KEY',
      'SUPABASE_ANON_KEY',
      'SUPABASE_SERVICE_ROLE_KEY',
      'SUPABASE_SECRET_KEY',
      'SUPABASE_DB_URL',
      'DATABASE_URL',
      'POSTGRES_URL',
      'PGHOST',
      'PGPORT',
      'PGUSER',
      'PGPASSWORD',
      'PGDATABASE',
    ].every(name => !(name in env))

  if (!isolated) {
    console.error('FAIL: unit-test environment retained a live database credential')
    process.exitCode = 1
    return
  }

  console.log('PASS: unit tests use isolated Supabase placeholders')
}

if (process.argv.includes('--selftest')) {
  selftest()
} else {
  console.log('Running unit tests with isolated Supabase placeholders; live database credentials removed.')
  const executable = process.platform === 'win32' ? 'npx.cmd' : 'npx'
  const result = spawnSync(executable, ['--no-install', 'vitest', 'run', ...process.argv.slice(2)], {
    cwd: process.cwd(),
    env,
    stdio: 'inherit',
    shell: process.platform === 'win32',
  })

  if (result.error) {
    console.error('Failed to start Vitest:', result.error.message)
    process.exitCode = 1
  } else {
    process.exitCode = result.status ?? 1
  }
}
