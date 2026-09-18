#!/usr/bin/env node

// Vercel is a legacy, disabled connection for Avenize. Cloudflare is the
// production serving path and controlled promotion boundary. Keep this
// ignoreCommand fail-closed even if a stale Vercel project setting still
// points at this script.
//
// Vercel ignoreCommand contract: exit 0 = skip deployment.
process.exit(0)
