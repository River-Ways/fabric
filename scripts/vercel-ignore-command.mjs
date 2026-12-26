#!/usr/bin/env node

// Keep automatic Git deployments disabled while Cloudflare remains the live
// production origin. Controlled/manual Vercel Preview deployments are permitted
// for candidate validation; no Preview action may promote production aliases.
// Production cutover requires a verified Vercel candidate and explicit approval.
//
// Vercel ignoreCommand contract: exit 0 = skip automatic Git deployment.
process.exit(0)
