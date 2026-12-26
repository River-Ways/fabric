#!/usr/bin/env node

// Vercel Preview deployments are allowed for validation. Production remains
// intentionally paused until the Vercel candidate is independently verified
// and the production cutover is explicitly approved.
const ref = process.env.VERCEL_GIT_COMMIT_REF ?? ''
const environment = process.env.VERCEL_ENV ?? ''

if (ref === 'main' || environment === 'production') {
  console.log('Avenize production deployment is paused pending release approval.')
  process.exit(0)
}

console.log('Allowing non-production Vercel Preview deployment.')
process.exit(1)
