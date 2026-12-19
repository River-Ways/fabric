#!/usr/bin/env node
/**
 * Last line of defence for a build that Cloudflare publishes directly.
 *
 * `deploy:cloudflare` already refuses an unconfigured artifact, but Cloudflare's
 * own builds (Workers Builds / Pages) run `npm run build` and publish the
 * output without passing through that path. That is how a bundle whose only
 * Supabase URL was https://placeholder.supabase.co reached production while
 * every guarded path reported success.
 *
 * This runs at the end of `build`. It is a no-op unless a publishing
 * environment is detected, so local and PR builds without credentials keep
 * working.
 */
import { inspectBundle, publishGateProblems } from './lib/bundle-env.mjs'

const { publisher, problems } = publishGateProblems(inspectBundle('dist/assets'))

if (!publisher) {
  console.log('Publish gate: not a Cloudflare publishing build — skipped.')
  process.exit(0)
}

if (problems.length > 0) {
  console.error(`Publish gate: refusing to publish this artifact (${publisher}).`)
  for (const problem of problems) console.error(`  - ${problem}`)
  console.error('')
  console.error('Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in the build environment.')
  process.exit(1)
}

console.log(`Publish gate: artifact is configured and publishable (${publisher}).`)
