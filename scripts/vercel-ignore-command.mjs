#!/usr/bin/env node

// Vercel is a Preview validation lane only. The main branch must never trigger
// a Vercel production deployment; the production host/cutover remains a separate
// controlled decision. Fail closed for unknown or missing Vercel context.
const ref = (process.env.VERCEL_GIT_COMMIT_REF ?? '').trim()
const target = (process.env.VERCEL_ENV ?? '').trim()
const pullRequestId = (process.env.VERCEL_GIT_PULL_REQUEST_ID ?? '').trim()

if (target === 'preview' && ref && ref !== 'main' && pullRequestId) {
  console.log(`Vercel Preview permitted for PR #${pullRequestId} on branch: ${ref}`)
  // Vercel ignoreCommand: non-zero means continue with the Preview build.
  process.exit(1)
}

console.log(`Vercel deployment skipped (target=${target || 'unknown'}, ref=${ref || 'unknown'}).`)
process.exit(0)
