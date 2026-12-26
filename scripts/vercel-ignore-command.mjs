#!/usr/bin/env node

// Automatic Git deployments remain disabled in vercel.json. This hook allows
// controlled Preview candidates from non-production branches when explicitly
// created for validation, but skips Production and the main branch.
const environment = process.env.VERCEL_ENV ?? ''
const branch = process.env.VERCEL_GIT_COMMIT_REF ?? ''

if (environment === 'preview' && branch && branch !== 'main') {
  process.exit(1) // Build this Preview candidate.
}

process.exit(0) // Fail closed: skip production, main, or unknown contexts.
