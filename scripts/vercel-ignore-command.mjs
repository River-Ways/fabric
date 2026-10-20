#!/usr/bin/env node

// Avenize is preparing a controlled migration back to Vercel.
// The ignore-command contract is: exit 0 skips the deployment; non-zero
// continues with the build. Keep preview validation possible while production
// domains remain on the current host.
console.log('Vercel migration validation: continue with deployment.')
process.exit(1)
