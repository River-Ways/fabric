#!/usr/bin/env node

// Vercel's ignoreCommand contract: exit 0 skips the deployment; non-zero
// allows the build to proceed. Do not silently disable every deployment.
// Any future deployment filtering must be explicit, documented, and tested.
process.exit(1)
