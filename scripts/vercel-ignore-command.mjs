#!/usr/bin/env node
import { shouldBuildVercelPreview } from './vercel-preview-policy.mjs'

// Vercel Ignored Build Step contract: exit 0 skips; exit 1 builds.
// Only PR Preview deployments may build. Production/main always skip.
const shouldBuild = shouldBuildVercelPreview(process.env)
console.log(shouldBuild
  ? 'Vercel PR Preview allowed; production aliases remain disabled.'
  : 'Vercel deployment skipped by fail-closed Preview-only policy.')
process.exit(shouldBuild ? 1 : 0)
