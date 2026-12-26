#!/usr/bin/env node
/**
 * Publish a public, backend-disabled Cloudflare Workers Preview.
 *
 * The preview must never inherit production Supabase credentials. Production
 * deploys continue to use deploy:cloudflare and its strict bundle checks.
 */
import { spawnSync } from 'node:child_process'
import { resolve } from 'node:path'

const root = resolve(import.meta.dirname, '..')
const npmCli = process.env.npm_execpath

if (!npmCli) {
  console.error('Run this script through npm run deploy:preview so npm_execpath is available.')
  process.exit(1)
}

const env = {
  ...process.env,
  AVENIZE_PREVIEW_NO_BACKEND: '1',
  AVENIZE_PREVIEW_LOCAL: '1',
  REQUIRE_DEPLOY_ENV: '1',
  VITE_SUPABASE_URL: '',
  VITE_SUPABASE_ANON_KEY: '',
  VITE_SITE_URL: process.env.VITE_SITE_URL || 'https://avenize.com',
}

function runNpm(args, label) {
  console.log(`\n==> ${label}`)
  const result = spawnSync(process.execPath, [npmCli, ...args], {
    cwd: root,
    env,
    stdio: 'inherit',
  })
  if (result.error) {
    console.error(result.error.message)
    process.exit(1)
  }
  if (result.status !== 0) process.exit(result.status ?? 1)
}

runNpm(['run', 'verify:deploy-env'], 'Verify backend-disabled preview environment')
runNpm(['run', 'build'], 'Build preview without Supabase credentials')
runNpm(['run', 'verify:cloudflare-build'], 'Verify preview artifact has no backend credentials')
runNpm([
  'exec',
  '--yes',
  '--package=wrangler@4.135.0',
  '--',
  'wrangler',
  'preview',
  '--config',
  'wrangler.preview.jsonc',
  '--ignore-base-config',
], 'Publish isolated Cloudflare Workers Preview')
